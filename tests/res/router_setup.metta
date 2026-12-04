; Exercise the real router with isolated state and no external messaging/logging.
!(import! &self ./src/utils)
(= (log $level $component $message) ())
(= (commChannelSend $message) ())
!(import! &plugin-default ./plugins/router/default)

(= (installRouterTestCatalog)
   (add-atom &self
      (routerCatalog
         ((routine ((provider Recorder) (model "routine-model") (api_token_var ROUTINE_KEY) (openaiapi_url none)))
          (premium ((provider Recorder) (model "premium-model") (api_token_var PREMIUM_KEY) (openaiapi_url none)))))))
