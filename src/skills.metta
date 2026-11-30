; Compatibility entry point. Omega may have already loaded the tool registry.
!(if (== () (collapse (match &self (: add-tool $type) $type)))
     (import! &self (joinPath ((projectRootDirectory) "src" "tools")))
     ())
