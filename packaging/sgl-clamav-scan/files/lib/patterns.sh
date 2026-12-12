# clamscan -v の出力から「エラー行」を判定するための共通パターン定義。
# clamav-weekly-scan (raw出力からのエラー抽出) と clamav-notify-chatwork
# (エラーの集計・要約) の両方から source して、判定基準がずれないようにする。
#
# clamscan -v のファイル単位の結果行は "<path>: <status>" の形式で出る。
# <status> が以下のいずれかなら正常系（エラーではない）。
#   OK / Empty file / Excluded / Symbolic link
# ウイルス検出は別カウントなので " FOUND$" で判定し、エラーには含めない。
# 上記以外の "<path>: <reason>" 行（Access denied, lstat() failed 等）を
# 「ファイル単位のスキャンエラー」として扱う。
CLAMSCAN_FILE_LINE_RE='^/.+: .+$'
CLAMSCAN_OK_SUFFIX_RE=' (OK|Empty file|Excluded|Symbolic link)$'
CLAMSCAN_FOUND_SUFFIX_RE=' FOUND$'

# LibClamAV エンジン自体が出す警告/エラー行。ファイル名を含まないため、
# 直前の "Scanning <path>" 行から対象ファイルを補って記録する。
CLAMSCAN_LIBCLAMAV_RE='^LibClamAV (Warning|Error):'
