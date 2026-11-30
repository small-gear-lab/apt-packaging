/* Protocol abuse test for mutter's input-method-v2 / virtual-keyboard-v1: each case is one connection.
 * The harness checks, after every case, that the compositor is still there. */
#define _GNU_SOURCE
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <wayland-client.h>
#include "input-method-unstable-v2-client-protocol.h"
#include "virtual-keyboard-unstable-v1-client-protocol.h"

static struct wl_compositor *compositor;
static struct wl_subcompositor *subcompositor;
static struct wl_shm *shm;
static struct wl_seat *seat;
static struct zwp_input_method_manager_v2 *imm;
static struct zwp_virtual_keyboard_manager_v1 *vkm;
static uint32_t done_count;
static int unavailable;

static void reg_global (void *d, struct wl_registry *r, uint32_t name, const char *iface, uint32_t v)
{
  if (!strcmp (iface, "wl_compositor")) compositor = wl_registry_bind (r, name, &wl_compositor_interface, 4);
  else if (!strcmp (iface, "wl_subcompositor")) subcompositor = wl_registry_bind (r, name, &wl_subcompositor_interface, 1);
  else if (!strcmp (iface, "wl_shm")) shm = wl_registry_bind (r, name, &wl_shm_interface, 1);
  else if (!strcmp (iface, "wl_seat")) seat = wl_registry_bind (r, name, &wl_seat_interface, 1);
  else if (!strcmp (iface, "zwp_input_method_manager_v2")) imm = wl_registry_bind (r, name, &zwp_input_method_manager_v2_interface, 1);
  else if (!strcmp (iface, "zwp_virtual_keyboard_manager_v1")) vkm = wl_registry_bind (r, name, &zwp_virtual_keyboard_manager_v1_interface, 1);
}
static void reg_remove (void *d, struct wl_registry *r, uint32_t n) {}
static const struct wl_registry_listener reg_l = { reg_global, reg_remove };

static void im_activate (void *d, struct zwp_input_method_v2 *i) {}
static void im_deactivate (void *d, struct zwp_input_method_v2 *i) {}
static void im_surr (void *d, struct zwp_input_method_v2 *i, const char *t, uint32_t c, uint32_t a) {}
static void im_cause (void *d, struct zwp_input_method_v2 *i, uint32_t c) {}
static void im_content (void *d, struct zwp_input_method_v2 *i, uint32_t h, uint32_t p) {}
static void im_done (void *d, struct zwp_input_method_v2 *i) { done_count++; }
static void im_unavail (void *d, struct zwp_input_method_v2 *i) { unavailable = 1; }
static const struct zwp_input_method_v2_listener im_l = { im_activate, im_deactivate, im_surr, im_cause, im_content, im_done, im_unavail };

static int memfd_with (size_t real, int fill)
{
  int fd = memfd_create ("keymap", 0);
  if (real) { if (ftruncate (fd, real) < 0) perror ("ftruncate"); }
  (void) fill;
  return fd;
}

static struct wl_buffer *make_buffer (int w, int h)
{
  int fd = memfd_create ("buf", 0);
  struct wl_shm_pool *pool;
  struct wl_buffer *buffer;
  ftruncate (fd, w * h * 4);
  pool = wl_shm_create_pool (shm, fd, w * h * 4);
  buffer = wl_shm_pool_create_buffer (pool, 0, w, h, w * 4, WL_SHM_FORMAT_ARGB8888);
  wl_shm_pool_destroy (pool);
  close (fd);
  return buffer;
}

int main (int argc, char **argv)
{
  struct wl_display *dpy = wl_display_connect (NULL);
  struct wl_registry *reg;
  const char *test = argc > 1 ? argv[1] : "";

  if (!dpy) { fprintf (stderr, "connect failed\n"); return 2; }
  reg = wl_display_get_registry (dpy);
  wl_registry_add_listener (reg, &reg_l, NULL);
  wl_display_roundtrip (dpy);

  if (!strcmp (test, "probe"))
    {
      printf ("probe: im=%d vk=%d\n", imm != NULL, vkm != NULL);
      return imm && vkm ? 0 : 3;
    }
  if (!imm || !vkm || !compositor || !seat) { fprintf (stderr, "globals missing\n"); return 3; }

  if (!strcmp (test, "vk-short-keymap"))
    {
      /* says 4096 bytes, the file has none; and one that is shrunk after the request */
      struct zwp_virtual_keyboard_v1 *vk = zwp_virtual_keyboard_manager_v1_create_virtual_keyboard (vkm, seat);
      int fd = memfd_with (0, 0);
      zwp_virtual_keyboard_v1_keymap (vk, WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, fd, 4096);
      zwp_virtual_keyboard_v1_key (vk, 1, 30, 1);
      zwp_virtual_keyboard_v1_key (vk, 2, 30, 0);
      fd = memfd_with (8192, 'x');
      zwp_virtual_keyboard_v1_keymap (vk, WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, fd, 8192);
      ftruncate (fd, 0);
      zwp_virtual_keyboard_v1_key (vk, 3, 31, 1);
      wl_display_roundtrip (dpy);
    }
  else if (!strcmp (test, "vk-huge-keymap"))
    {
      struct zwp_virtual_keyboard_v1 *vk = zwp_virtual_keyboard_manager_v1_create_virtual_keyboard (vkm, seat);
      int fd = memfd_with (0, 0);
      zwp_virtual_keyboard_v1_keymap (vk, WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, fd, 0xffffffffu);
      zwp_virtual_keyboard_v1_key (vk, 1, 0xfffffff0u, 1);
      zwp_virtual_keyboard_v1_key (vk, 2, 30, 7);
      wl_display_roundtrip (dpy);
    }
  else if (!strcmp (test, "vk-no-keymap"))
    {
      struct zwp_virtual_keyboard_v1 *vk = zwp_virtual_keyboard_manager_v1_create_virtual_keyboard (vkm, seat);
      zwp_virtual_keyboard_v1_key (vk, 1, 30, 1);
      wl_display_roundtrip (dpy);
    }
  else if (!strcmp (test, "vk-stuck-key"))
    {
      /* a modifier pressed and the client gone */
      struct zwp_virtual_keyboard_v1 *vk = zwp_virtual_keyboard_manager_v1_create_virtual_keyboard (vkm, seat);
      int fd = memfd_with (16, 0);
      zwp_virtual_keyboard_v1_keymap (vk, WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, fd, 16);
      zwp_virtual_keyboard_v1_key (vk, 1, 42, 1);
      zwp_virtual_keyboard_v1_key (vk, 2, 42, 1);
      wl_display_roundtrip (dpy);
    }
  else
    {
      struct zwp_input_method_v2 *im = zwp_input_method_manager_v2_get_input_method (imm, seat);
      struct wl_surface *s1, *s2;
      struct zwp_input_popup_surface_v2 *p1, *p2;
      zwp_input_method_v2_add_listener (im, &im_l, NULL);
      wl_display_roundtrip (dpy);

      if (!strcmp (test, "second-im"))
        {
          struct zwp_input_method_v2 *im2 = zwp_input_method_manager_v2_get_input_method (imm, seat);
          zwp_input_method_v2_add_listener (im2, &im_l, NULL);
          wl_display_roundtrip (dpy);
          printf ("second-im: unavailable=%d\n", unavailable);
        }
      else if (!strcmp (test, "popup-twice"))
        {
          s1 = wl_compositor_create_surface (compositor);
          p1 = zwp_input_method_v2_get_input_popup_surface (im, s1);
          p2 = zwp_input_method_v2_get_input_popup_surface (im, s1);
          wl_surface_commit (s1);
          wl_display_roundtrip (dpy);
          (void) p1; (void) p2;
        }
      else if (!strcmp (test, "popup-reuse"))
        {
          int i;
          s1 = wl_compositor_create_surface (compositor);
          for (i = 0; i < 20; i++)
            {
              p1 = zwp_input_method_v2_get_input_popup_surface (im, s1);
              wl_surface_commit (s1);
              wl_display_roundtrip (dpy);
              zwp_input_popup_surface_v2_destroy (p1);
              wl_display_roundtrip (dpy);
            }
          s2 = wl_compositor_create_surface (compositor);
          p2 = zwp_input_method_v2_get_input_popup_surface (im, s2);
          wl_surface_destroy (s2);      /* surface before its popup resource */
          wl_display_roundtrip (dpy);
          zwp_input_popup_surface_v2_destroy (p2);
          wl_surface_destroy (s1);
          wl_display_roundtrip (dpy);
        }
      else if (!strcmp (test, "popup-subsurface"))
        {
          /* a popup with a subsurface (and one under that), taken apart in several orders */
          struct wl_surface *s3;
          struct wl_subsurface *sub, *sub2;
          int round;
          for (round = 0; round < 3; round++)
            {
              s1 = wl_compositor_create_surface (compositor);
              p1 = zwp_input_method_v2_get_input_popup_surface (im, s1);
              s2 = wl_compositor_create_surface (compositor);
              s3 = wl_compositor_create_surface (compositor);
              sub = wl_subcompositor_get_subsurface (subcompositor, s2, s1);
              sub2 = wl_subcompositor_get_subsurface (subcompositor, s3, s2);
              wl_subsurface_set_position (sub, 4, 4);
              wl_subsurface_set_position (sub2, 2, 2);
              wl_surface_attach (s3, make_buffer (8, 8), 0, 0);
              wl_surface_commit (s3);
              wl_surface_attach (s2, make_buffer (16, 16), 0, 0);
              wl_surface_commit (s2);
              wl_surface_attach (s1, make_buffer (40, 24), 0, 0);
              wl_surface_commit (s1);
              wl_display_roundtrip (dpy);
              wl_subsurface_set_position (sub, 8, 8);
              wl_surface_commit (s1);
              wl_display_roundtrip (dpy);
              if (round == 0) { wl_surface_destroy (s3); wl_surface_destroy (s2); zwp_input_popup_surface_v2_destroy (p1); wl_surface_destroy (s1); }
              else if (round == 1) { wl_surface_destroy (s1); wl_surface_destroy (s2); wl_surface_destroy (s3); zwp_input_popup_surface_v2_destroy (p1); }
              else { zwp_input_popup_surface_v2_destroy (p1); wl_surface_destroy (s1); wl_surface_destroy (s3); wl_surface_destroy (s2); }
              wl_display_roundtrip (dpy);
              (void) sub; (void) sub2;
            }
        }
      else if (!strcmp (test, "popup-surface-first"))
        {
          s1 = wl_compositor_create_surface (compositor);
          p1 = zwp_input_method_v2_get_input_popup_surface (im, s1);
          wl_surface_commit (s1);
          wl_display_roundtrip (dpy);
          wl_surface_destroy (s1);
          wl_display_roundtrip (dpy);
          zwp_input_method_v2_destroy (im);
          wl_display_roundtrip (dpy);
          (void) p1;
        }
      else if (!strcmp (test, "bad-text"))
        {
          zwp_input_method_v2_commit_string (im, "\xf0\x9f");              /* cut in the middle of a character */
          zwp_input_method_v2_set_preedit_string (im, "\xff\xfe\xf0", 5, -3);
          zwp_input_method_v2_delete_surrounding_text (im, 0xffffffffu, 0xffffffffu);
          zwp_input_method_v2_commit (im, done_count);
          zwp_input_method_v2_commit (im, 0xdeadbeef);
          wl_display_roundtrip (dpy);
        }
      else if (!strcmp (test, "grab-twice"))
        {
          int i;
          for (i = 0; i < 5; i++) zwp_input_method_v2_grab_keyboard (im);
          wl_display_roundtrip (dpy);
        }
      else
        { fprintf (stderr, "unknown case %s\n", test); return 4; }
    }

  wl_display_roundtrip (dpy);
  printf ("%s: finished, connection %s\n", test, wl_display_get_error (dpy) ? "was closed by the compositor" : "ok");
  return 0;
}
