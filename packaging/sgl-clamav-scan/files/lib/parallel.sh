# ファイルリストを clamd (clamdscan --fdpass) で並列スキャンする共通関数。
# clamscan は単一スレッドで遅いため、clamd を使う。
# - clamd の MaxFileSize(25M) を超えるファイルだけ従来どおり clamscan(200M上限)で別途スキャンする
# - スキャン中に消えたファイル(No such file or directory)はエラーではなく件数だけ数える
#
# 使い方: parallel_scan <リストファイル(改行区切り)> <作業ディレクトリ>
# 戻り値: 0=異常なし / 1=感染あり / 2=ファイル単位のエラーあり / 3=clamd に接続できない
# 作業ディレクトリに found.txt(FOUND行) と errors.txt(エラー行) を出力し、
# PS_SCANNED / PS_INFECTED / PS_ERRORS / PS_VANISHED を設定する。
SCAN_JOBS=${SCAN_JOBS:-4}
CLAMD_MAX_BYTES=26214400
# clamscan の --max-filesize / --max-scansize。これを超えるファイルは clamscan が警告なしでスキップするので、
# こちらで先に拾って skipped.txt(サイズ<TAB>パス、大きい順)に記録する。両者は必ず揃えること。
CLAMSCAN_MAX=1024M
CLAMSCAN_MAX_BYTES=1073741824

parallel_scan() {
  _list=$1
  _w=$2
  : > "$_w/small.list"; : > "$_w/large.list"; : > "$_w/skipped.list"; : > "$_w/skipped.txt"
  : > "$_w/found.txt"; : > "$_w/errors.txt"; : > "$_w/cant-access.txt"
  PS_SCANNED=0; PS_INFECTED=0; PS_ERRORS=0; PS_VANISHED=0
  PS_SKIPPED=0; PS_SMALL_FILES=0; PS_LARGE_FILES=0; PS_SMALL_SEC=0; PS_LARGE_SEC=0

  if ! clamdscan --ping 3:2 > /dev/null 2>&1; then
    echo "clamd に接続できない" >&2
    return 3
  fi

  xargs -d '\n' -r -a "$_list" stat --printf='%s\t%n\n' 2> /dev/null |
    awk -F'\t' -v max="$CLAMD_MAX_BYTES" -v skipmax="$CLAMSCAN_MAX_BYTES" \
        -v s="$_w/small.list" -v l="$_w/large.list" -v k="$_w/skipped.list" -v kt="$_w/skipped.unsorted" '
      { p = substr($0, index($0, "\t") + 1)
        if ($1 + 0 > skipmax) { print p > k; print $1 "\t" p > kt }
        else if ($1 + 0 > max) print p > l
        else print p > s }'
  if [ -s "$_w/skipped.unsorted" ]; then
    sort -t"$(printf '\t')" -k1,1nr "$_w/skipped.unsorted" > "$_w/skipped.txt"
  fi
  PS_SKIPPED=$(wc -l < "$_w/skipped.txt" | tr -d ' ')

  PS_SMALL_FILES=$(wc -l < "$_w/small.list" | tr -d ' ')
  PS_LARGE_FILES=$(wc -l < "$_w/large.list" | tr -d ' ')
  _t0=$(date +%s)

  if [ -s "$_w/small.list" ]; then
    split -n "l/$SCAN_JOBS" -d "$_w/small.list" "$_w/part."
    for _p in "$_w"/part.[0-9][0-9]; do
      ( clamdscan --fdpass --no-summary -f "$_p" > "$_p.out" 2>&1; date +%s > "$_p.end" ) &
    done
  fi
  if [ -s "$_w/large.list" ]; then
    ( clamscan -v --no-summary --follow-dir-symlinks=0 --follow-file-symlinks=0 \
        --max-filesize=$CLAMSCAN_MAX --max-scansize=$CLAMSCAN_MAX \
        --file-list="$_w/large.list" > "$_w/large.out" 2>&1; date +%s > "$_w/large.end" ) &
  fi
  wait

  # 各系統の所要秒数(clamd 側は並列ジョブのうち最後に終わったものまで)
  _e=$(cat "$_w"/part.[0-9][0-9].end 2> /dev/null | sort -n | tail -n 1)
  [ -n "$_e" ] && PS_SMALL_SEC=$((_e - _t0))
  _e=$(cat "$_w/large.end" 2> /dev/null)
  [ -n "$_e" ] && PS_LARGE_SEC=$((_e - _t0))

  cat "$_w"/part.[0-9][0-9].out "$_w/large.out" 2> /dev/null |
    awk -v d="$_w" '
      # clamscan -v の "Scanning <path>" を覚えておき、ファイル名を含まない LibClamAV の警告/エラー行に補う
      /^Scanning / { last = substr($0, 10); next }
      /^LibClamAV (Warning|Error):/ { print (last != "" ? last ": " : "") $0 > (d "/errors.txt"); next }
      / FOUND$/ { print > (d "/found.txt"); next }
      / (OK|Empty file|Excluded|Symbolic link)$/ { next }
      /No such file or directory/ { v++; next }
      /^ERROR: Can.t access file / { print > (d "/cant-access.txt"); next }
      /^WARNING: .*: Can.t access file$/ { print > (d "/cant-access.txt"); next }
      NF { print > (d "/errors.txt") }
      END { print v + 0 > (d "/vanished.count") }'

  # clamdscan は、消えたファイルにも権限エラーにも "ERROR: Can't access file <path>" としか出さない。
  # clamscan も同様に "WARNING: <path>: Can't access file" としか出さない。
  # スキャン中に判定すると競合するので、いったん全部集めて、完了後に存在確認して振り分ける。
  #   存在しない -> スキャン中に消えたファイル(件数だけ数える)
  #   存在する   -> 本物のアクセスエラー(errors.txt へ)
  _vanished=$(cat "$_w/vanished.count")
  while IFS= read -r _line; do
    case "$_line" in
      "WARNING: "*)
        _path=${_line#WARNING: }
        _path=${_path%: Can?t access file}
        ;;
      *) _path=${_line#ERROR: Can?t access file } ;;
    esac
    if [ -e "$_path" ] || [ -L "$_path" ]; then
      printf '%s\n' "$_line" >> "$_w/errors.txt"
    else
      _vanished=$((_vanished + 1))
    fi
  done < "$_w/cant-access.txt"

  PS_VANISHED=$_vanished
  PS_INFECTED=$(wc -l < "$_w/found.txt" | tr -d ' ')
  PS_ERRORS=$(wc -l < "$_w/errors.txt" | tr -d ' ')
  _total=$(wc -l < "$_list" | tr -d ' ')
  PS_SCANNED=$((_total - PS_VANISHED - PS_ERRORS - PS_SKIPPED))

  if [ "$PS_INFECTED" -gt 0 ]; then return 1; fi
  if [ "$PS_ERRORS" -gt 0 ]; then return 2; fi
  return 0
}

# サマリ用: clamd と clamscan(25MB超)の内訳を出力する
print_scan_breakdown() {
  echo "Files via clamd (<=25MB): $PS_SMALL_FILES (${PS_SMALL_SEC}s, $SCAN_JOBS jobs)"
  echo "Files via clamscan (>25MB): $PS_LARGE_FILES (${PS_LARGE_SEC}s)"
  echo "Skipped, too large (>$CLAMSCAN_MAX, not scanned): $PS_SKIPPED"
}

# シグネチャ更新。freshclam 常駐サービスが動いていれば、そちらが更新して clamd も自動再読込するので
# 何もしない(常駐が /var/log/clamav/freshclam.log のロックを持つため、並行して呼ぶと必ず競合する)。
# 常駐が止まっているときだけ自分で更新する。更新に失敗しても手元のシグネチャで続行する。
update_signatures() {
  if systemctl is-active --quiet clamav-freshclam.service; then
    # 常駐が止まっていないのに DB が古い場合だけ警告する
    if [ -n "$(find /var/lib/clamav -maxdepth 1 -name 'daily.c[lv]d' -mtime +3)" ]; then
      echo "WARNING: daily signature database is older than 3 days although clamav-freshclam.service is active" >&2
    fi
    return 0
  fi
  /usr/bin/freshclam --quiet || echo "WARNING: freshclam update failed; continuing with existing signatures" >&2
}
