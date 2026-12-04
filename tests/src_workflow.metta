!(import! &self ./tests/lib/utils)
!(import! &self ../src/helper.py)
!(import! &self ../src/fileio.py)
!(import! &self ./src/utils)
!(import! &self ../src/logger.py)
!(import! &self ./src/log)
!(import! &self ./src/skills)
!(import! &self ./plugins/workflow/workflow)
!(import! &self ../plugins/workflow/skill_catalog.py)

(= (pluginWorkflowInstructionsDir) (get-state &test-instructions-dir))

(= (send $msg)
   (progn (change-state! &test-workflow-message $msg) ()))

!(change-state! &workflow_active_name "")

(= (count-test-skill)
   (expression-count-item (getSkills) (test-skill "Test skill to demonstrate workflow by sending message to the user" (message))))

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
!(test (fixture-link-exists "linked-tools/skill.metta") True)
;; none of the linked fixtures is listed
!(test (string_length (workflow-catalog (instructionsDir))) 0)
!(test (rejected-workflow "linked-directory") True)
!(test (rejected-workflow "linked-instructions") True)
!(test (rejected-workflow "linked-skills") True)
!(test (rejected-workflow "linked-tools") True)

;; No shell or metta skills are registered in this fixture.
!(change-state! &test-instructions-dir (joinPath ((projectRootDirectory) "plugins" "workflow" "instructions")))
!(test (invalid-workflow-rejected "../../../memory/workflow_space") True)
!(test (invalid-workflow-rejected "./test-workflow") True)
!(test (invalid-workflow-rejected "test-workflow;") True)
!(test (rejected-workflow "missing-workflow") True)
!(test (get-state &workflow_active_name) "")
!(test (count-test-skill) 0)

(= (count-research-skills)
   ((expression-count-item (getSkills) (research-start "Create research project folders" (research_name topic)))
    (expression-count-item (getSkills) (research-step "Mark research step done" (research_name step result next_action)))
    (expression-count-item (getSkills) (research-checkpoint "Pause for user approval" (researchname message)))
    (expression-count-item (getSkills) (research-complete "Finish research and unload workflow" (researchname)))
    (expression-count-item (getSkills) (load-research-dynamic-instructions " Load a generated file into active context" (researchname_in_quotes filename_in_quotes)))
    (expression-count-item (getSkills) (research-write-file "Write a UTF-8 file inside an existing research project" (research_name relative_path content)))
    (expression-count-item (getSkills) (researchDir "Get research directory" ()))))

!(test (progn
         (collapse (workflow-load-instructions "test-workflow"))
         (count-test-skill))
       1)

!(test (let $res (collapse (workflow-load-instructions test-workflow))
         (= (cons (cons Error (cons $_ $error)) ()) $res))
       True)

!(test (progn
         (collapse (workflow-load-instructions test-workflow))
         (count-test-skill))
       1)

!(test (progn
         (add-skill test-skill "Test skill to demonstrate workflow by sending message to the user" (message))
         (count-test-skill))
       1)

!(test (progn
         (collapse (workflow-unload-instructions))
         (count-test-skill))
       0)

!(test (progn
         (collapse (workflow-load-instructions test-workflow))
         (count-test-skill))
       1)

!(test (progn
         (collapse (workflow-unload-instructions))
         (count-test-skill))
       0)

!(test (progn
         (collapse (workflow-load-instructions research-workflow))
         (count-research-skills))
       (1 1 1 1 1 1 1))

!(test (progn
         (collapse (workflow-unload-instructions))
         (count-research-skills))
       (0 0 0 0 0 0 0))

!(test (progn
         (collapse (workflow-load-instructions research-workflow))
         (count-research-skills))
       (1 1 1 1 1 1 1))

!(test (progn
         (collapse (workflow-unload-instructions))
         (count-research-skills))
       (0 0 0 0 0 0 0))

!(test (collapse (match &self (dynamic-skill nop (nop $description $args)) ($description $args)))
       (("Perform no action." ())))

!(test (let $res (nop)
         (= (cons Error (cons $_ $error)) $res))
       False)

;;========================== List of available workflows =======================
; tests/res/workflows holds one workflow per frontmatter case

(= (fixture-catalog) (workflow-catalog "./tests/res/workflows"))

(= (catalog-entry $name $description)
   (strings-concat ("<skill><name>" $name "</name><description>" $description "</description></skill>")))

(= (workflows-available-text)
   (match &self (= (prompt-extension workflows-available) $text) $text))

; valid frontmatter is listed with its description
!(test (contains-text (fixture-catalog) (catalog-entry "valid-single" "Single line description. Use when testing."))
       True)

; a folded description is joined by YAML into one line
!(test (contains-text (fixture-catalog) (catalog-entry "valid-folded" "Folded description over two lines."))
       True)

; an unquoted ": " inside a value is quoted and parsed again
!(test (contains-text (fixture-catalog) (catalog-entry "colon-description" "Use when: the user asks for it"))
       True)

; the description is escaped for the prompt markup
!(test (contains-text (fixture-catalog) (catalog-entry "escaped-description" "Compare a &lt; b &amp; c."))
       True)

; a name that differs from the directory is listed under the directory name
!(test (contains-text (fixture-catalog) (catalog-entry "name-mismatch" "Listed under its directory name."))
       True)

; workflows without frontmatter, with broken YAML or without a description are
; left out, and description.txt is not read
!(test (contains-text (fixture-catalog) "<name>no-frontmatter</name>") False)
!(test (contains-text (fixture-catalog) "<name>broken-yaml</name>") False)
!(test (contains-text (fixture-catalog) "<name>empty-description</name>") False)
!(test (contains-text (fixture-catalog) "<name>legacy-description</name>") False)
!(test (contains-text (fixture-catalog) "Old description that is no longer read") False)

; a directory without SKILL.md is not a workflow
!(test (contains-text (fixture-catalog) "<name>not-a-skill</name>") False)

; a block description keeps its lines, and an indented "---" inside it does
; not end the frontmatter
!(test (contains-text (fixture-catalog) "<skill><name>block-description</name><description>Write a report using this layout:") True)
!(test (contains-text (fixture-catalog) "---") True)
!(test (contains-text (fixture-catalog) "Details</description></skill>") True)

; a file that is not UTF-8 or a value YAML cannot build, such as the date
; 2026-02-30, leaves out only that workflow
!(test (contains-text (fixture-catalog) "<name>invalid-utf8</name>") False)
!(test (contains-text (fixture-catalog) "<name>invalid-date</name>") False)

; a description over 1024 characters or a SKILL.md over 500 lines is left out
!(test (contains-text (fixture-catalog) "<name>long-description</name>") False)
!(test (contains-text (fixture-catalog) "<name>long-file</name>") False)

; a workflow may be loaded exactly when it is listed
!(test (string_length (workflow-load-problem "./tests/res/workflows/valid-single")) 0)
!(test (contains-text (workflow-load-problem "./tests/res/workflows/long-file") "more than the limit of 500") True)
!(test (contains-text (workflow-load-problem "./tests/res/workflows/no-frontmatter") "does not start with YAML frontmatter") True)

; a SKILL.md saved with a byte-order mark is read like any other
!(test (contains-text (fixture-catalog) (catalog-entry "bom-skill" "Saved with a byte-order mark.")) True)

; the description.txt hint is given only when the description is missing
!(test (contains-text (workflow-load-problem "./tests/res/workflows/legacy-description") "description.txt is no longer read") True)
!(test (contains-text (workflow-load-problem "./tests/res/workflows/legacy-long-file") "description.txt") False)

; the list tells the agent how to load a workflow and which value to pass
!(test (contains-text (fixture-catalog) "call `workflow-load-instructions <workflow_name>`") True)
!(test (contains-text (fixture-catalog) "the value of that skill's `<name>` field") True)

; no workflows give no list at all
!(test (string_length (workflow-catalog "./tests/res/workflows-none")) 0)

; refresh puts the shipped workflows into the prompt with their frontmatter
; descriptions
!(test (progn
         (workflow-refresh-list)
         (let $text (workflows-available-text)
           (contains-text $text "<skill><name>research-workflow</name><description>End-to-end research workflow.")))
       True)

!(test (progn
         (workflow-refresh-list)
         (let $text (workflows-available-text)
           (contains-text $text "<skill><name>test-workflow</name><description>Demonstrates the workflow plugin")))
       True)

; repeated refreshes keep a single list in the prompt
!(test (progn
         (workflow-refresh-list)
         (workflow-refresh-list)
         (let $all (collapse (workflows-available-text))
           (and (!= $all ()) (== (cdr-atom $all) ()))))
       True)

;;========================== Research workflow file access =======================
!(change-state! &test-workspace (py-call (tempfile.TemporaryDirectory)))
(= (memoryDirectory) (py-call (.__enter__ (get-state &test-workspace))))
(= (pluginWorkflowMemoryDir) (joinPath ((memoryDirectory) "workflow_space")))
!(test (py-call (fileio.prepare_workflow_directory (memoryDirectory) (pluginWorkflowMemoryDir))) True)

;; Discovery also excludes invalid names when those directories exist.
!(make-dirs (joinPath ((pluginWorkflowMemoryDir) "test-workflow;")))
!(make-dirs (joinPath ((pluginWorkflowMemoryDir) "listed-workflow")))
!(test (directory-dirs (pluginWorkflowMemoryDir)) ("listed-workflow"))

;; Fail any attempt to invoke the shell in this test process, even after
;; removing the agent-facing skill from the registry.
!(remove-skill shell)
!(test (collapse (match &self (dynamic-skill shell $_) shell)) ())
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
