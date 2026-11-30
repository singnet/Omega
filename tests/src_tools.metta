!(import! &self ./tests/lib/utils)
!(import! &self ../src/helper.py)
!(import! &self ./src/utils)
; Load the registry through the compatibility entry point used by older plugins.
!(import! &self ./src/skills)

; Define the selected channel and memory path used by the Telegram prompt
; registration test.
(= (commchannel) telegram)
(= (memoryDirectory) (joinPath ((projectRootDirectory) "memory")))

!(import! &self (library lib_llm))
!(import! &self ../src/providers.py)
!(import! &self ./src/loop)
(= (provider) Test)
(= (getPrompt $provider) "Test prompt")
(= (getHistory) "")

!(test (contains-text (once (getContext)) " TOOLS: ") True)

;; A plugin importing the old path must preserve the running registry.
!(remove-tool nop)
!(import! &self ./src/skills)
!(test (collapse (match &self (dynamic-tool nop $_) nop)) ())

!(test (progn
         (add-tool test-tool "This is a test tool" (test_arg))
         (expression-count-item (getRegisteredTools) (test-tool "This is a test tool" (test_arg))))
       1)

!(test (progn
         (add-tool test-tool-2 "This is a test tool" (test_arg))
         (add-tool test-tool-2 "This is a test tool" (test_arg))
         (expression-count-item (getRegisteredTools) (test-tool-2 "This is a test tool" (test_arg))))
       1)

!(test (progn
         (remove-tool test-tool)
         (expression-count-item (getRegisteredTools) (test-tool "This is a test tool" (test_arg))))
       0)

!(test (progn
         (add-skill legacy-tool "Legacy registration" ())
         (add-tool legacy-tool "Updated registration" (value))
         (expression-count-item (getSkills) (legacy-tool "Updated registration" (value))))
       1)
!(test (expression-count-item (getRegisteredTools) (legacy-tool "Legacy registration" ())) 0)
!(test (contains-text (py-call (str (collectTools))) "LLMTool[name='legacy-tool'") True)
!(test (progn
         (remove-skill legacy-tool)
         (expression-count-item (getRegisteredTools) (legacy-tool "Updated registration" (value))))
       0)
!(test (contains-text (py-call (str (collectTools))) "LLMTool[name='legacy-tool'") False)
!(test (== (getSkillRules) (getToolRules)) True)

!(test (progn
         (add-prompt-extension test-prompt "TEST PROMPT EXTENSION")
         (contains-text (getPromptExtensions) "TEST PROMPT EXTENSION"))
       True)

!(test (progn
         (remove-prompt-extension test-prompt)
         (contains-text (getPromptExtensions) "TEST PROMPT EXTENSION"))
       False)

!(test (progn
         (addTelegramPromptExtension)
         (contains-text (getPromptExtensions) "TELEGRAM ROUTING:"))
       True)

!(test (progn
         (remove-prompt-extension tg-prompt)
         (contains-text (getPromptExtensions) "TELEGRAM ROUTING:"))
       False)

(= (on-heartbeat $iter)
   (let $count (get-state &test_heartbeat_counter)
     (change-state! &test_heartbeat_counter (+ $count $iter))))

!(test (progn
         (change-state! &test_heartbeat_counter 0)
         (add-heartbeat-listener test-heartbeat (|-> ($iter) (on-heartbeat $iter)))
         (heartbeat 1)
         (heartbeat 2)
         (remove-heartbeat-listener test-heartbeat)
         (get-state &test_heartbeat_counter))
       3)

!(test (progn
         (change-state! &test_heartbeat_counter 0)
         (add-heartbeat-listener test-heartbeat (|-> ($iter) (on-heartbeat $iter)))
         (remove-heartbeat-listener test-heartbeat)
         (heartbeat 1)
         (get-state &test_heartbeat_counter))
       0)

!(test (read-file "does-not-exist") (empty))
