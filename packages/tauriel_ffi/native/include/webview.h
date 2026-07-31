/*
 * ABI subset from webview/webview 0.12.0.
 * Source: https://github.com/webview/webview/blob/0.12.0/core/include/webview/webview.h
 * License: ../LICENSE.webview
 */

#ifndef TAURIEL_WEBVIEW_H
#define TAURIEL_WEBVIEW_H

#ifdef __cplusplus
extern "C" {
#endif

typedef void *webview_t;

typedef enum {
  WEBVIEW_HINT_NONE,
  WEBVIEW_HINT_MIN,
  WEBVIEW_HINT_MAX,
  WEBVIEW_HINT_FIXED
} webview_hint_t;

typedef enum {
  WEBVIEW_ERROR_MISSING_DEPENDENCY = -5,
  WEBVIEW_ERROR_CANCELED = -4,
  WEBVIEW_ERROR_INVALID_STATE = -3,
  WEBVIEW_ERROR_INVALID_ARGUMENT = -2,
  WEBVIEW_ERROR_UNSPECIFIED = -1,
  WEBVIEW_ERROR_OK = 0,
  WEBVIEW_ERROR_DUPLICATE = 1,
  WEBVIEW_ERROR_NOT_FOUND = 2
} webview_error_t;

webview_t webview_create(int debug, void *window);
webview_error_t webview_destroy(webview_t w);
webview_error_t webview_run(webview_t w);
webview_error_t webview_terminate(webview_t w);
webview_error_t webview_set_title(webview_t w, const char *title);
webview_error_t webview_set_size(webview_t w, int width, int height,
                                 webview_hint_t hints);
webview_error_t webview_navigate(webview_t w, const char *url);

#ifdef __cplusplus
}
#endif

#endif
