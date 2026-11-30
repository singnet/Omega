!(import! &self ./tests/lib/utils)
!(import! &self ../src/helper.py)
!(import! &self ../src/fileio.py)
!(import! &self ./src/utils)
!(import! &self ../src/logger.py)
!(import! &self ./src/log)
!(import! &self ./src/tools)
!(import! &self ./plugins/workflow/workflow)

(= (pluginWorkflowInstructionsDir) (get-state &test-instructions-dir))

(= (send $msg)
   (progn (change-state! &test-workflow-message $msg) ()))

!(change-state! &workflow_active_name "")

(= (count-test-tool)
   (expression-count-item (getRegisteredTools) (test-tool "Test tool to demonstrate workflow by sending message to the user" (message))))

(= (rejected-workflow $name)
   (let $results (collapse (workflow-load-instructions $name))
     (= ((Error $_ "ERROR: invalid workflow name")) $results)))

(= (invalid-workflow-rejected $name)
   (let $results (collapse (workflow-load-instructions $name))
     (let ((Error $_ $message)) $results
       (and (contains-text $message "ERROR: invalid workflow name")
            (contains-text $message "start with an ASCII letter or digit")))))

;; Verify each fixture is a real link to an existing target before exercising
;; discovery and loading through the same entry points used by the agent.
!(change-state! &test-instructions-dir (joinPath ((projectRootDirectory) "tests" "res" "workflow-links")))
(= (fixture-link-exists $relative)
   (let $path (joinPath ((instructionsDir) $relative))
     (and (workflow-symlink $path) (or (exists-file $path) (exists-directory $path)))))
!(test (fixture-link-exists "linked-directory") True)
!(test (fixture-link-exists "linked-instructions/SKILL.md") True)
!(test (fixture-link-exists "linked-skills/skill.metta") True)
!(test (fixture-link-exists "linked-tools/tools.metta") True)
!(test (fixture-link-exists "linked-description/description.txt") True)
!(test (workflow-list-available) ())
!(test (rejected-workflow "linked-directory") True)
!(test (rejected-workflow "linked-instructions") True)
!(test (rejected-workflow "linked-skills") True)
!(test (rejected-workflow "linked-tools") True)

;; No shell or metta tools are registered in this fixture.
!(change-state! &test-instructions-dir (joinPath ((projectRootDirectory) "plugins" "workflow" "instructions")))
!(test (invalid-workflow-rejected "../../../memory/workflow_space") True)
!(test (invalid-workflow-rejected "./test-workflow") True)
!(test (invalid-workflow-rejected "test-workflow;") True)
!(test (rejected-workflow "missing-workflow") True)
!(test (get-state &workflow_active_name) "")
!(test (count-test-tool) 0)

(= (count-research-tools)
   ((expression-count-item (getRegisteredTools) (research-start "Create research project folders" (research_name topic)))
    (expression-count-item (getRegisteredTools) (research-step "Mark research step done" (research_name step result next_action)))
    (expression-count-item (getRegisteredTools) (research-checkpoint "Pause for user approval" (researchname message)))
    (expression-count-item (getRegisteredTools) (research-complete "Finish research and unload workflow" (researchname)))
    (expression-count-item (getRegisteredTools) (load-research-dynamic-instructions " Load a generated file into active context" (researchname_in_quotes filename_in_quotes)))
    (expression-count-item (getRegisteredTools) (research-write-file "Write a UTF-8 file inside an existing research project" (research_name relative_path content)))
    (expression-count-item (getRegisteredTools) (researchDir "Get research directory" ()))))

!(test (progn
         (collapse (workflow-load-instructions "test-workflow"))
         (count-test-tool))
       1)

!(test (let $res (collapse (workflow-load-instructions test-workflow))
         (= (cons (cons Error (cons $_ $error)) ()) $res))
       True)

!(test (progn
         (collapse (workflow-load-instructions test-workflow))
         (count-test-tool))
       1)

!(test (progn
         (add-tool test-tool "Test tool to demonstrate workflow by sending message to the user" (message))
         (count-test-tool))
       1)

!(test (progn
         (collapse (workflow-unload-instructions))
         (count-test-tool))
       0)

!(test (progn
         (collapse (workflow-load-instructions test-workflow))
         (count-test-tool))
       1)

!(test (progn
         (collapse (workflow-unload-instructions))
         (count-test-tool))
       0)

!(test (progn
         (collapse (workflow-load-instructions research-workflow))
         (count-research-tools))
       (1 1 1 1 1 1 1))

!(test (progn
         (collapse (workflow-unload-instructions))
         (count-research-tools))
       (0 0 0 0 0 0 0))

!(test (progn
         (collapse (workflow-load-instructions research-workflow))
         (count-research-tools))
       (1 1 1 1 1 1 1))

!(test (progn
         (collapse (workflow-unload-instructions))
         (count-research-tools))
       (0 0 0 0 0 0 0))

!(test (collapse (match &self (dynamic-tool nop (nop $description $args)) ($description $args)))
       (("Perform no action." ())))

!(test (let $res (nop)
         (= (cons Error (cons $_ $error)) $res))
       False)

!(change-state! &test-workspace (py-call (tempfile.TemporaryDirectory)))
(= (memoryDirectory) (py-call (.__enter__ (get-state &test-workspace))))
(= (pluginWorkflowMemoryDir) (joinPath ((memoryDirectory) "workflow_space")))
!(test (py-call (fileio.prepare_workflow_directory (memoryDirectory) (pluginWorkflowMemoryDir))) True)

(= (compat-file $file) (joinPath ((memoryDirectory) "compat" $file)))
!(make-dirs (joinPath ((memoryDirectory) "compat")))
!(write-file (compat-file "SKILL.md") "Fixture instructions")
!(change-state! &test-instructions-dir (memoryDirectory))

;; Instructions alone are a complete workflow.
!(collapse (workflow-load-instructions "compat"))
!(test (get-state &workflow_active_name) "compat")
!(collapse (workflow-unload-instructions))
!(test (get-state &workflow_active_name) "")

;; Existing workflows use the original filename and declaration head.
!(write-file (compat-file "skill.metta") "(skill legacy-probe \"Legacy\" ())")
(= (legacy-count) (expression-count-item (getRegisteredTools) (legacy-probe "Legacy" ())))
(= (current-count) (expression-count-item (getRegisteredTools) (current-probe "Current" ())))
!(collapse (workflow-load-instructions "compat"))
!(test (legacy-count) 1)
!(collapse (workflow-unload-instructions))
!(test (legacy-count) 0)

;; During migration only the canonical file is loaded.
!(write-file (compat-file "tools.metta") "(tool current-probe \"Current\" ())")
!(collapse (workflow-load-instructions "compat"))
!(test ((legacy-count) (current-count)) (0 1))
!(collapse (workflow-unload-instructions))
!(test ((legacy-count) (current-count)) (0 0))
!(change-state! &test-instructions-dir (joinPath ((projectRootDirectory) "plugins" "workflow" "instructions")))

;; Discovery also excludes invalid names when those directories exist.
!(make-dirs (joinPath ((pluginWorkflowMemoryDir) "test-workflow;")))
!(make-dirs (joinPath ((pluginWorkflowMemoryDir) "listed-workflow")))
!(test (directory-dirs (pluginWorkflowMemoryDir)) ("listed-workflow"))

;; Fail any attempt to invoke the shell in this test process, even after
;; removing the agent-facing tool from the registry.
!(remove-tool shell)
!(test (collapse (match &self (dynamic-tool shell $_) shell)) ())
!(translatePredicate (abolish (Predicate (quote (/ shell 2)))))
!(change-state! &test-shell-called False)
(= (shell $command)
   (progn (change-state! &test-shell-called True) "Unexpected shell call"))

!(collapse (workflow-load-instructions research-workflow))
(= (test-research-path $folder $file) (joinPath ((researchDir) $folder $file)))

!(research-start "study.v0.2" "Research topic")
!(test (contains-text (get-state &test-workflow-message) "Created project: ") True)
!(test (exists-directory (test-research-path "study.v0.2" "src")) True)
!(test (exists-directory (test-research-path "study.v0.2" "data")) True)
!(test (exists-directory (test-research-path "study.v0.2" "runs")) True)
!(test (exists-directory (test-research-path "study.v0.2" "figures")) True)
!(test (read-file (test-research-path "study.v0.2" "topic.txt")) "Research topic")

!(research-start "study;" "Rejected topic")
!(test (contains-text (get-state &test-workflow-message) "ERROR: invalid research name") True)
!(research-start "../outside" "Rejected topic")
!(test (contains-text (get-state &test-workflow-message) "ERROR: invalid research name") True)
!(test (exists-directory (joinPath ((pluginWorkflowMemoryDir) "outside"))) False)
!(test (get-state &test-shell-called) False)

!(research-step "-study" "step" "result" "next")
!(test (contains-text (get-state &test-workflow-message) "ERROR: invalid research name") True)
!(research-checkpoint ".study" "Plan ready")
!(test (contains-text (get-state &test-workflow-message) "ERROR: invalid research name") True)
!(research-complete "study..old")
!(test (contains-text (get-state &test-workflow-message) "ERROR: invalid research name") True)
!(test (get-state &workflow_active_name) research-workflow)

!(research-write-file "study.v0.2" "02_plan.md" "Approved plan")
!(research-write-file "study.v0.2" "runs/result.txt" "Saved result")
!(test (read-file (test-research-path "study.v0.2" "runs/result.txt")) "Saved result")
!(load-research-dynamic-instructions "study.v0.2" "02_plan.md")
!(test (prompt-extension workflow_active_instructions) "Approved plan")

!(load-research-dynamic-instructions "../outside" "plan.md")
!(test (contains-text (get-state &test-workflow-message) "ERROR: invalid research name") True)
!(load-research-dynamic-instructions "study.v0.2" "../fixture.md")
!(test (contains-text (get-state &test-workflow-message) "ERROR: invalid filename") True)

(= (test-external-file) (joinPath ((pluginWorkflowMemoryDir) "fixture.md")))
!(write-file (test-external-file) "External fixture")
!(py-call (os.symlink (test-external-file) (test-research-path "study.v0.2" "external.md")))
!(test (exists-file (test-research-path "study.v0.2" "external.md")) True)
!(load-research-dynamic-instructions "study.v0.2" "external.md")
!(test (contains-text (get-state &test-workflow-message) "ERROR: path traversal rejected") True)
!(test (prompt-extension workflow_active_instructions) "Approved plan")

;; An existing file in place of a required directory must prevent topic writes.
!(make-dirs (joinPath ((researchDir) "blocked")))
!(write-file (test-research-path "blocked" "data") "Directory blocker")
!(research-start "blocked" "Rejected topic")
!(test (contains-text (get-state &test-workflow-message) "ERROR: could not create research project directories") True)
!(test (exists-file (test-research-path "blocked" "topic.txt")) False)

!(make-dirs (joinPath ((researchDir) "linked-topic")))
!(py-call (os.symlink (test-external-file) (test-research-path "linked-topic" "topic.txt")))
!(research-start "linked-topic" "Rejected topic")
!(test (get-state &test-workflow-message) "ERROR: unsafe research topic path")
!(test (read-file (test-external-file)) "External fixture")

;; An escaping link in the directory layout must prevent any topic write.
!(make-dirs (joinPath ((researchDir) "linked-src")))
!(py-call (os.symlink (pluginWorkflowMemoryDir) (test-research-path "linked-src" "src")))
!(research-start "linked-src" "Rejected topic")
!(test (contains-text (get-state &test-workflow-message) "ERROR: could not create research project directories") True)
!(test (exists-file (test-research-path "linked-src" "topic.txt")) False)

!(py-call (os.rename (researchDir) (joinPath ((pluginWorkflowMemoryDir) "saved-research"))))
!(test (collapse (let $d (researchDir) (strings-concat ($d "/study/00_problem.md")))) ())
!(py-call (os.symlink (pluginWorkflowMemoryDir) (joinPath ((pluginWorkflowMemoryDir) "research"))))
!(test (collapse (researchDir)) ())

;; A linked workflow_space is rejected even if its target lives inside memoryDirectory.
!(let $target (joinPath ((memoryDirectory) "saved-workflow"))
   (progn
     (py-call (os.rename (pluginWorkflowMemoryDir) $target))
     (py-call (os.symlink $target (pluginWorkflowMemoryDir)))))
!(research-start "linked-workflow" "Rejected topic")
!(test (contains-text (get-state &test-workflow-message) "ERROR: could not create research project directories") True)
!(test (collapse (researchDir)) ())

!(py-call (.cleanup (get-state &test-workspace)))
!(test (collapse (let $d (researchDir) (strings-concat ($d "/study/00_problem.md")))) ())
!(collapse (research-complete "study.v0.2"))
!(test (contains-text (get-state &test-workflow-message) "Research directory is unavailable.") True)
!(test (get-state &workflow_active_name) "")
