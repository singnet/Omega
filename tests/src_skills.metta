!(import! &self (library lib_import))
!(import! &self ./tests/lib/utils)
!(import! &self ../src/helper.py)
!(import! &self ./src/utils)
!(import! &self ./src/skills)

; Define the selected channel and memory path used by the Telegram prompt
; registration test.
(= (commchannel) telegram)
(= (memoryDirectory) (joinPath ((projectRootDirectory) "memory")))

; used by prompt-extension
!(import! &self ./src/loop)

!(test (progn
         (add-skill test-skill "This is a test skill" (test_arg))
         (expression-count-item (getSkills) (test-skill "This is a test skill" (test_arg))))
       1)

!(test (progn
         (add-skill test-skill-2 "This is a test skill" (test_arg))
         (add-skill test-skill-2 "This is a test skill" (test_arg))
         (expression-count-item (getSkills) (test-skill-2 "This is a test skill" (test_arg))))
       1)

!(test (progn
         (remove-skill test-skill)
         (expression-count-item (getSkills) (test-skill "This is a test skill" (test_arg))))
       0)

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

!(test (shell "printf '<%s>' \"Authorization: Bearer TEST\"") "<Authorization: Bearer TEST>")
!(test (shell "exit 0") "")
!(test (shell "exit 124") timeout_error)
!(test (shell "exit 137") timeout_error)
!(test (catch (shell "exit 7")) (Error shell "Shell exited with status 7"))
!(test (catch (shell "printf 'missing argument' >&2; exit 2"))
       (Error shell "Shell exited with status 2\nmissing argument"))
!(test (progn
         (change-state! &error ())
         (let $rc (catch (shell "curl -s -H "))
           (if (HandleError $rc $feedback)
               (and (contains-text $feedback "ALERT_FAILED")
                    (contains-text $feedback "Shell exited with status 2"))
               False)))
       True)
!(test (metta "(shell \"printf '<%s>' \\\"two words\\\"\")") (repr (swrite "<two words>")))
!(test (case (catch (metta "(shell \"curl -s -H \"Authorization: Bearer TEST\" http://example.invalid\")"))
         (((Error $where $message) $message) ($other unexpected-success)))
       "shell expects one command argument. Escape double quotes inside the MeTTa string.")
!(test (metta "(quote (shell a b))") (repr (swrite (quote (shell a b)))))
