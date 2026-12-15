// SwipeActions' macOS half: AppKit's scroll gesture phases, which Chromium's wheel events drop,
// and trackpad haptics. Everything here runs on the main thread, where Electron's main JS runs.

#import <AppKit/AppKit.h>
#include <node_api.h>

typedef struct {
  NSEventPhase phase;
  NSEventPhase momentum;
} Transition;

static id monitor = nil;
static napi_threadsafe_function listener = NULL;

static const char *phaseName(NSEventPhase phase) {
  if (phase & NSEventPhaseBegan) return "began";
  if (phase & NSEventPhaseEnded) return "ended";
  if (phase & NSEventPhaseCancelled) return "cancelled";
  if (phase & NSEventPhaseMayBegin) return "mayBegin";
  if (phase & NSEventPhaseChanged) return "changed";
  if (phase & NSEventPhaseStationary) return "stationary";
  return "none";
}

static void callListener(napi_env env, napi_value callback, void *context, void *data) {
  Transition *transition = data;
  if (env && callback) {
    napi_value args[2];
    napi_value global;
    napi_create_string_utf8(env, phaseName(transition->phase), NAPI_AUTO_LENGTH, &args[0]);
    napi_create_string_utf8(env, phaseName(transition->momentum), NAPI_AUTO_LENGTH, &args[1]);
    napi_get_global(env, &global);
    napi_call_function(env, global, callback, 2, args, NULL);
  }
  free(transition);
}

static void stopMonitor(void) {
  if (monitor) {
    [NSEvent removeMonitor:monitor];
    monitor = nil;
  }
  if (listener) {
    napi_release_threadsafe_function(listener, napi_tsfn_abort);
    listener = NULL;
  }
}

static napi_value Watch(napi_env env, napi_callback_info info) {
  size_t argc = 1;
  napi_value callback;
  napi_valuetype type;
  napi_get_cb_info(env, info, &argc, &callback, NULL, NULL);
  if (argc < 1 || napi_typeof(env, callback, &type) != napi_ok || type != napi_function) {
    napi_throw_type_error(env, NULL, "watch() takes a callback");
    return NULL;
  }
  if (![NSThread isMainThread]) {
    napi_throw_error(env, NULL, "watch() must run on the main thread");
    return NULL;
  }
  stopMonitor();

  napi_value name;
  napi_create_string_utf8(env, "SwipeActionsScrollPhases", NAPI_AUTO_LENGTH, &name);
  napi_threadsafe_function created;
  if (napi_create_threadsafe_function(env, callback, NULL, name, 0, 1, NULL, NULL, NULL, callListener, &created) !=
      napi_ok) {
    napi_throw_error(env, NULL, "could not create the scroll phase listener");
    return NULL;
  }
  napi_unref_threadsafe_function(env, created);
  listener = created;

  // Only transitions are reported, not the stream of "changed" events between them.
  monitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskScrollWheel
                                                  handler:^NSEvent *(NSEvent *event) {
                                                    NSEventPhase phase = event.phase;
                                                    NSEventPhase momentum = event.momentumPhase;
                                                    BOOL transition =
                                                        (phase != NSEventPhaseNone && phase != NSEventPhaseChanged) ||
                                                        (momentum != NSEventPhaseNone && momentum != NSEventPhaseChanged);
                                                    if (transition && listener) {
                                                      Transition *data = malloc(sizeof(Transition));
                                                      if (data) {
                                                        data->phase = phase;
                                                        data->momentum = momentum;
                                                        if (napi_call_threadsafe_function(listener, data,
                                                                                          napi_tsfn_nonblocking) != napi_ok)
                                                          free(data);
                                                      }
                                                    }
                                                    return event;
                                                  }];
  return NULL;
}

static napi_value Unwatch(napi_env env, napi_callback_info info) {
  stopMonitor();
  return NULL;
}

static napi_value Haptic(napi_env env, napi_callback_info info) {
  if ([NSThread isMainThread]) {
    [[NSHapticFeedbackManager defaultPerformer] performFeedbackPattern:NSHapticFeedbackPatternGeneric
                                                       performanceTime:NSHapticFeedbackPerformanceTimeNow];
  }
  return NULL;
}

static void cleanup(void *arg) { stopMonitor(); }

NAPI_MODULE_INIT(/* napi_env env, napi_value exports */) {
  napi_property_descriptor methods[] = {
      {"watch", NULL, Watch, NULL, NULL, NULL, napi_default, NULL},
      {"unwatch", NULL, Unwatch, NULL, NULL, NULL, napi_default, NULL},
      {"haptic", NULL, Haptic, NULL, NULL, NULL, napi_default, NULL},
  };
  napi_define_properties(env, exports, sizeof(methods) / sizeof(methods[0]), methods);
  napi_add_env_cleanup_hook(env, cleanup, NULL);
  return exports;
}
