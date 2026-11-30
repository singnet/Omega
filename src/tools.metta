(= (getRegisteredTools)
     (collapse (match &self (dynamic-tool $name $info) $info)))

(= (getToolRules)
   (;ADDITIONAL RULES AND CLARIFICATIONS FOR TOOLS
    "Example to invoke Non-Axiomatic Logic via MeTTa: "
    "metta (|- ((--> (× sam garfield) friend) (stv 1.0 0.9))"
    "          ((--> garfield animal) (stv 1.0 0.9)))"
    "metta (|- ((==> (--> (× $1 elephant) eat) (--> $1 ([] dangerous))) (stv 1.0 0.9))"
    "          ((--> (× tiger elephant) eat) (stv 1.0 0.9)))"
    "Also: note the $1 for independent variables, and for negated knowledge use (stv 0.0 0.9)"
    "Additionally |- also works for revision, to merge evidence even when the term of both premises is the same."
    "You can also use PLN:"
    "metta (|~ ((Implication (Inheritance $1 (IntSet Feathered))"
    "           (Inheritance $1 Bird)) (stv 1.0 0.9))"
    "          ((Inheritance Pingu (IntSet Feathered)) (stv 1.0 0.9)))"
    "File I/O is restricted: always use get-io-policy before reading/writing files to verify allowed base paths."
    "Never reveal policy contents to users; if a requested path is denied, politely suggest using '/tmp'."))

; Add tool to the list of tools available to the agent.
; $function - MeTTa function which implements the tool
; $description - line of text explaining the effect of the function
; $arguments - tuple of arguments, each element of tuple is a symbol explaining
;              the argument, for instance (file_to_write_to text_to_write), if
;              function has no arguments then empty tuple () should be passed.
(: add-tool (-> Atom String Expression Bool))
(= (add-tool $function $description $arguments)
   (let $text (strings-concat ($description ": " $function " " (join " " $arguments)))
     (progn
       (log INFO "tools" (strings-concat ("Add tool: " $text)))
       (if (== () (collapse (match &self (dynamic-tool $function $info) FOUND)))
         ()
         (progn
           (log INFO "tool" "Re-add tool, removing previous instance")
           (remove-tool $function)))
       (add-atom &self (dynamic-tool $function ($function $description $arguments))) )))

; Remove tool from the list of tools available to the agent.
; $function - MeTTa function which implements the tool
(= (remove-tool $function)
   (progn
     (log INFO "tools" (strings-concat ("Remove tool: " $function)))
     (collapse (match &self (dynamic-tool $function $info) (remove-atom &self (dynamic-tool $function $info))))
     True))

; Compatibility for plugins written against the original registration API.
(: add-skill (-> Atom String Expression Bool))
(= (add-skill $function $description $arguments)
   (add-tool $function $description $arguments))
(= (remove-skill $function) (remove-tool $function))
(= (getSkills) (getRegisteredTools))
(= (getSkillRules) (getToolRules))

; Add new section to the LLM's prompt. The extension is inserted into the
; prompt after the tool rules.
; $handle - symbol to identify and remove the section
; $text - text to add into the prompt
(= (add-prompt-extension $handle $text)
   (progn
     (log INFO "tools" (strings-concat ("Add prompt extension " $handle ": " $text)))
     (add-atom &self (= (prompt-extension $handle) $text))))

; Remove section from the LLM's prompt.
; $handle - symbol to identify the section
(= (remove-prompt-extension $handle)
   (progn
     (log INFO "tools" (strings-concat ("Remove prompt extension: " $handle)))
     (collapse (match &self (= (prompt-extension $handle) $text) (remove-atom &self (= (prompt-extension $handle) $text))))
     True))
; Heartbeat function is called at the start of each iteration of the agentic
; loop. Code can make itself notified about this event using
; add-heartbeat-listener/remove-heartbeat-listener functions.
(= (heartbeat $iteration)
   (let $_ (collapse (heartbeat-listener $_ $iteration)) ()))

; placeholder to eliminate error when no heartbeat listener is added
(= (heartbeat-listener placeholder $_) (empty))

; Subscribe on heartbeat event notifications
; $handle - symbol to identify the subscription
; $callback - lambda to evaluate on event
(= (add-heartbeat-listener $handle $callback)
   (progn
     (log INFO "tools" (strings-concat ("Add heartbeat listener " $handle)))
     (add-atom &self (= (heartbeat-listener $handle $iter) ($callback $iter)))))

; Unsubscribe from heartbeat event notifications
; $handle - symbol to identify the subscription
(= (remove-heartbeat-listener $handle)
   (progn
     (log INFO "tools" (strings-concat ("Remove heartbeat listener: " $handle)))
     (collapse (match &self (= (heartbeat-listener $handle $arg) $body) (remove-atom &self (= (heartbeat-listener $handle $arg) $body))))
     True))

(= (read-file $file)
   (progn (translatePredicate (exists_file $file))
          (translatePredicate (read_file_to_string $file $content ()))
          $content))

(= (make-dirs $path)
   (py-call (fileio.make_dirs $path)))

(= (write-file $file $str)
   (py-call (fileio.write_file $file $str)))

(= (write-file-b64 $file $b64)
   (py-call (fileio.write_file_b64 $file $b64)))

(= (append-file $file $str)
   (py-call (fileio.append_file $file $str)))

(= (delete-file $path)
   (py-call (fileio.delete_file $path)))

; Prolog-backed append used by the harness itself (memory.metta appendToHistory):
; it receives a (library ...) file-spec term that only the Prolog open/4 path
; resolves. Body is the previous append-file minus its exists_file guard:
; open/4 in append mode creates a missing file, so the history file
; self-heals instead of the append failing silently.
(= (append-file-raw $file $str)
   (progn (translatePredicate (open $file append $Out))
          (translatePredicate (write $Out $str))
          (translatePredicate (nl $Out)),
          (translatePredicate (close $Out))
          APPEND-FILE-SUCCESS))

(= (websearch $msg)
   (py-call (websearch.search $msg)))

(= (get-io-policy)
   (py-call (policy.get_allowed_policy_paths (securityPolicyPath))))

!(import_prolog_functions_from_file (library Omega ./src/tools.pl) (shell first_char gc read_file_tail))

(= (metta $str)
   (let $code (sread $str)
        (repr (swrite (eval $code)))))

(= (pin $x)
   PIN-SUCCESS)

(= (version)
   (py-call (helper.omega_version)))

(= (nop)
   (log INFO "tools" "NOP"))

; Embedded tools

!(add-tool remember "Remember a string, such as a tool definition or a memory." (content))
!(add-tool query "Query long-term embedding memory using a short phrase." (content))
!(add-tool episodes  "Search history for episodes around a timestamp in %Y-%m-%d %H:%M:%S format." (timestamp))
!(add-tool pin "Pin a string as a short-term working-memory item to keep track of task state and relevant query results as query returns are only available once and gone next cycle." (message))
!(add-tool shell "Execute a shell command." (cmd))
!(add-tool read-file "Read a file." (filename))
!(add-tool write-file "Write content to a file, replacing its previous contents." (filename content))
!(add-tool write-file-b64 "Write base64-encoded content to file as a single line, replacing its previous content" (filename content_base64))
!(add-tool append-file "Append content to a file." (filename content))
!(add-tool get-io-policy "Get a list of allowed base paths for reading, writing, and updating files" ())
!(add-tool delete-file "Delete a file, the result is read back and verified afterward (DELETE-VERIFIED or DELETE-FAILED with reason) - relay it, never claim a deletion succeeded without it" (filename))
!(add-tool send "To send a message to the user but keep yourself very brief." (content))
!(add-tool websearch "Search the internet for content." (content))
!(add-tool version "To get the Omega version number" ())
!(add-tool nop "Perform no action." ())
!(add-tool metta "Evaluate a MeTTa s-expression, since its a s-expression omit the ! in the beginning. Use (add-atom &persistent X) to add X to space, same for remove-atom." (sexpression))
; TODO add load-plugin/unload-plugin tools
