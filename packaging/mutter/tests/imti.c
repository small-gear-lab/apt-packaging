/* A text-input-v3 client and an input-method-v2 client in one connection, for what needs both:
 * text that is deleted when the text input never gave surrounding text, and so on. */
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <wayland-client.h>
#include "input-method-unstable-v2-client-protocol.h"
#include "xdg-shell-client-protocol.h"
#include "text-input-unstable-v3-client-protocol.h"

static struct wl_compositor *compositor;
static struct wl_seat *seat;
static struct wl_shm *shm;
static struct xdg_wm_base *wm_base;
static struct zwp_text_input_manager_v3 *tim;
static struct zwp_input_method_manager_v2 *imm;
static int entered, activated;
static uint32_t done_count;

static void reg_global (void *d, struct wl_registry *r, uint32_t name, const char *iface, uint32_t v)
{
  if (!strcmp (iface, "wl_compositor")) compositor = wl_registry_bind (r, name, &wl_compositor_interface, 4);
  else if (!strcmp (iface, "wl_seat")) seat = wl_registry_bind (r, name, &wl_seat_interface, 1);
  else if (!strcmp (iface, "wl_shm")) shm = wl_registry_bind (r, name, &wl_shm_interface, 1);
  else if (!strcmp (iface, "xdg_wm_base")) wm_base = wl_registry_bind (r, name, &xdg_wm_base_interface, 1);
  else if (!strcmp (iface, "zwp_text_input_manager_v3")) tim = wl_registry_bind (r, name, &zwp_text_input_manager_v3_interface, 1);
  else if (!strcmp (iface, "zwp_input_method_manager_v2")) imm = wl_registry_bind (r, name, &zwp_input_method_manager_v2_interface, 1);
}
static void reg_remove (void *d, struct wl_registry *r, uint32_t n) {}
static const struct wl_registry_listener reg_l = { reg_global, reg_remove };

static void wm_ping (void *d, struct xdg_wm_base *w, uint32_t s) { xdg_wm_base_pong (w, s); }
static const struct xdg_wm_base_listener wm_l = { wm_ping };
static void xs_configure (void *d, struct xdg_surface *x, uint32_t s) { xdg_surface_ack_configure (x, s); }
static const struct xdg_surface_listener xs_l = { xs_configure };
static void tl_configure (void *d, struct xdg_toplevel *t, int32_t w, int32_t h, struct wl_array *s) {}
static void tl_close (void *d, struct xdg_toplevel *t) {}
static const struct xdg_toplevel_listener tl_l = { tl_configure, tl_close };

static void ti_enter (void *d, struct zwp_text_input_v3 *t, struct wl_surface *s) { entered = 1; }
static void ti_leave (void *d, struct zwp_text_input_v3 *t, struct wl_surface *s) { entered = 0; }
static void ti_preedit (void *d, struct zwp_text_input_v3 *t, const char *x, int32_t a, int32_t b) {}
static void ti_commit (void *d, struct zwp_text_input_v3 *t, const char *x) { printf ("    text input got commit_string \"%s\"\n", x ? x : "(null)"); }
static void ti_delete (void *d, struct zwp_text_input_v3 *t, uint32_t a, uint32_t b) { printf ("    text input got delete_surrounding_text(%u, %u)\n", a, b); }
static void ti_done (void *d, struct zwp_text_input_v3 *t, uint32_t s) {}
static const struct zwp_text_input_v3_listener ti_l = { ti_enter, ti_leave, ti_preedit, ti_commit, ti_delete, ti_done };

static void im_activate (void *d, struct zwp_input_method_v2 *i) { activated = 1; }
static void im_deactivate (void *d, struct zwp_input_method_v2 *i) { activated = 0; }
static void im_surr (void *d, struct zwp_input_method_v2 *i, const char *t, uint32_t c, uint32_t a) {}
static void im_cause (void *d, struct zwp_input_method_v2 *i, uint32_t c) {}
static void im_content (void *d, struct zwp_input_method_v2 *i, uint32_t h, uint32_t p) { printf ("    input method got purpose %u\n", p); }
static void im_done (void *d, struct zwp_input_method_v2 *i) { done_count++; }
static void im_unavail (void *d, struct zwp_input_method_v2 *i) {}
static const struct zwp_input_method_v2_listener im_l = { im_activate, im_deactivate, im_surr, im_cause, im_content, im_done, im_unavail };

int main (int argc, char **argv)
{
  const char *test = argc > 1 ? argv[1] : "";
  struct wl_display *dpy = wl_display_connect (NULL);
  struct wl_registry *reg;
  struct wl_surface *surface;
  struct xdg_surface *xs;
  struct xdg_toplevel *tl;
  struct zwp_text_input_v3 *ti;
  struct zwp_input_method_v2 *im;
  struct wl_shm_pool *pool;
  struct wl_buffer *buf;
  int fd, i;
  uint32_t purpose = ZWP_TEXT_INPUT_V3_CONTENT_PURPOSE_NORMAL;

  if (!dpy) return 2;
  reg = wl_display_get_registry (dpy);
  wl_registry_add_listener (reg, &reg_l, NULL);
  wl_display_roundtrip (dpy);
  if (!compositor || !seat || !shm || !wm_base || !tim || !imm) { fprintf (stderr, "globals missing\n"); return 3; }
  xdg_wm_base_add_listener (wm_base, &wm_l, NULL);

  surface = wl_compositor_create_surface (compositor);
  xs = xdg_wm_base_get_xdg_surface (wm_base, surface);
  xdg_surface_add_listener (xs, &xs_l, NULL);
  tl = xdg_surface_get_toplevel (xs);
  xdg_toplevel_add_listener (tl, &tl_l, NULL);
  xdg_toplevel_set_title (tl, "imti");
  wl_surface_commit (surface);
  wl_display_roundtrip (dpy);

  fd = memfd_create ("buf", 0);
  ftruncate (fd, 200 * 100 * 4);
  pool = wl_shm_create_pool (shm, fd, 200 * 100 * 4);
  buf = wl_shm_pool_create_buffer (pool, 0, 200, 100, 200 * 4, WL_SHM_FORMAT_ARGB8888);
  wl_surface_attach (surface, buf, 0, 0);
  wl_surface_commit (surface);

  if (!strcmp (test, "plain-window"))
    {
      /* a window that never enables a text input, for as long as the test needs it */
      for (i = 0; i < 150; i++) { wl_display_roundtrip (dpy); usleep (100000); }
      printf ("plain-window: done\n");
      return 0;
    }

  ti = zwp_text_input_manager_v3_get_text_input (tim, seat);
  zwp_text_input_v3_add_listener (ti, &ti_l, NULL);
  im = zwp_input_method_manager_v2_get_input_method (imm, seat);
  zwp_input_method_v2_add_listener (im, &im_l, NULL);

  for (i = 0; i < 200 && !entered; i++) { wl_display_roundtrip (dpy); usleep (30000); }
  if (!entered) { fprintf (stderr, "the window never got the text input focus\n"); return 5; }

  if (!strcmp (test, "purpose-date")) purpose = ZWP_TEXT_INPUT_V3_CONTENT_PURPOSE_DATE;
  zwp_text_input_v3_enable (ti);
  zwp_text_input_v3_set_content_type (ti, ZWP_TEXT_INPUT_V3_CONTENT_HINT_NONE, purpose);
  zwp_text_input_v3_set_cursor_rectangle (ti, 10, 10, 2, 16);
  if (!strcmp (test, "delete-with-surrounding"))
    zwp_text_input_v3_set_surrounding_text (ti, "あいう", 6, 6);
  /* "delete-no-surrounding" and "purpose-date" give no surrounding text at all */
  zwp_text_input_v3_commit (ti);
  for (i = 0; i < 200 && !(activated && done_count); i++) { wl_display_roundtrip (dpy); usleep (30000); }
  if (!activated) { fprintf (stderr, "the input method was never activated\n"); return 6; }

  if (!strncmp (test, "delete", 6))
    {
      zwp_input_method_v2_delete_surrounding_text (im, 1, 0);
      zwp_input_method_v2_commit_string (im, "x");
      zwp_input_method_v2_commit (im, done_count);
      for (i = 0; i < 5; i++) wl_display_roundtrip (dpy);
      zwp_input_method_v2_delete_surrounding_text (im, 0xffffffffu, 0xffffffffu);
      zwp_input_method_v2_commit (im, done_count);
      for (i = 0; i < 5; i++) wl_display_roundtrip (dpy);
    }

  printf ("%s: finished, connection %s\n", test, wl_display_get_error (dpy) ? "was closed by the compositor" : "ok");
  return 0;
}
