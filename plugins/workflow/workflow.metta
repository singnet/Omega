!(import! &self (library lib_spaces))

(= (pluginWorkflowInstructionsDir) (empty))
(= (pluginWorkflowMemoryDir) (empty))

(= (loadOmegaPlugin)
   (progn
     (change-state! &workflow_active_name "")
     (configure pluginWorkflowInstructionsDir (joinPath ((projectRootDirectory) "plugins" "workflow" "instructions")))
     (if (not (exists-directory (pluginWorkflowInstructionsDir)))
       (Error (_loadOmegaPlugin) (strings-concat ("Instructions directory: " (pluginWorkflowInstructionsDir) " doesn't exist")))
       (progn 
         (configure pluginWorkflowMemoryDir (joinPath ((memoryDirectory) workflow_space)))
         (log INFO "workflow-plugin" (strings-concat ("Creating working directory: " (pluginWorkflowMemoryDir))))
         (if (py-call (fileio.prepare_workflow_directory (memoryDirectory) (pluginWorkflowMemoryDir)))
           (progn
             (log INFO "workflow-plugin" "Adding plugin's tools")
             (add-tool workflow-load-instructions "Load an existing workflow instructions into the active context" (workflow_name))
             (add-tool workflow-unload-instructions "Unload active workflow from the active context" ())
             (add-tool workflow-refresh-list "Re-read available workflows from disk; use when a workflow was added or is missing from the list" ())
             (workflow-refresh-list)
             ())
           (Error (_loadOmegaPlugin) "Workflow working directory is unavailable. Set pluginWorkflowMemoryDir to a directory beneath memoryDirectory without symbolic links."))))))

;; ============ WORKFLOW LOADER ============

(= (get-existing-dir $dir)
   (if (exists-directory $dir)
     $dir
     (empty)))

(= (valid-file-or-folder-name $name)
   (py-call (fileio.validate_file_or_folder_name $name)))

(= (file-or-folder-name-error $kind)
   (strings-concat ("ERROR: invalid " $kind
                    ". Use 1 to 128 characters, start with an ASCII letter or digit, "
                    "and use only a-z, A-Z, 0-9, _, -, and . without consecutive dots (..).")))

(= (instructionsDir) (get-existing-dir (pluginWorkflowInstructionsDir)))

;; The configured root is trusted. Only direct directories and plain workflow
;; files beneath it are eligible for discovery and loading.
(= (workflow-symlink $path)
   (empty-to-bool (translatePredicate (read_link $path $_link $_target))))

;; Directory entries are strings. MeTTa callers can also pass an unquoted name.
(= (listed-workflow $base $name)
   (let $entry (if (== (get-metatype $name) Symbol) (swrite $name) $name)
     (if (is-alpha-member $entry (directory-dirs $base))
       (not (or (workflow-symlink (joinPath ($base $entry "SKILL.md")))
                (or (workflow-symlink (joinPath ($base $entry "tools.metta")))
                    (workflow-symlink (joinPath ($base $entry "skill.metta"))))))
       False)))

(= (workflow-load-instructions $name)
   (let $active (get-state &workflow_active_name)
     (if (== $active "")
       (if (not (valid-file-or-folder-name $name))
         (Error (quote (workflow-load-instructions $name)) (file-or-folder-name-error "workflow name"))
         (if (not (listed-workflow (instructionsDir) $name))
           (Error (quote (workflow-load-instructions $name)) "ERROR: invalid workflow name")
           (let $path (joinPath ((instructionsDir) $name "SKILL.md"))
             (if (not (exists-file $path))
               (Error (quote (workflow-load-instructions $name)) (strings-concat ("ERROR: skill file not found: " $path ". Try to call workflow-refresh-list")))
               (let $content (read-file $path)
                 (progn
                   (log INFO "workflow-plugin" (strings-concat ("Loading workflow instructions for: " $name)))
                   (add-prompt-extension workflow_active_instructions (active-instructions $content))
                   (add-workflow-tools $name)
                   (change-state! &workflow_active_name $name)
                   (send (strings-concat ("Loaded workflow: " $name
                                          ". Instructions active in context until completion.")))))))))
       (Error (quote (workflow-load-instructions $name)) (strings-concat ("ERROR: There is an active workflow: " $active ". Unload it before loading new one"))))))

(= (workflow-unload-instructions)
   (let $name (get-state &workflow_active_name)
     (if (== $name "")
       (Error (quote (workflow-unload-instructions)) "No active workflow is loaded")
       (progn
          (remove-prompt-extension workflow_active_instructions)
          (unload-workflow-tools)
          (change-state! &workflow_active_name "")
          (send (strings-concat ("Unloaded workflow: " $name)))
          ))))

(= (active-instructions $content)
   (strings-concat (" ACTIVE_WORKFLOW_INSTRUCTIONS: " $content
            " FOLLOW THESE INSTRUCTIONS UNTIL THE WORKFLOW IS COMPLETE"
            " AND YOU CALL (workflow-unload-instructions) OR THE WORKFLOW CALLS ITS COMPLETION FUNCTION."
            " EXECUTE ONLY COMMANDS YOU DEEM SAFE; OTHERWISE SKIP OR ASK THE USER.")))

(= (add-workflow-tools $name)
   (let $dir (joinPath ((instructionsDir) $name))
     (if (exists-file (joinPath ($dir "tools.metta")))
       (import-workflow-tools &workflow_tools tool (joinPath ($dir "tools")))
       (if (exists-file (joinPath ($dir "skill.metta")))
         (import-workflow-tools &workflow_skills skill (joinPath ($dir "skill")))
         ()))))

(= (import-workflow-tools $space $tag $path)
   (progn
     (import! $space $path)
     (collapse (match $space ($tag $func $desc $args) (add-tool $func $desc $args)))))

(= (unload-workflow-tools)
   (progn
     (clear-workflow-tools &workflow_tools tool)
     (clear-workflow-tools &workflow_skills skill)))

(= (clear-workflow-tools $space $tag)
   (progn
     (collapse (match $space ($tag $func $desc $args) (remove-tool $func)))
     (remove-all-atoms $space)))

(= (workflow-change-active-instructions $content)
   (progn
     (remove-prompt-extension workflow_active_instructions)
     (add-prompt-extension workflow_active_instructions $content)))

;;========================== Functions to load workflow description =======================
;; returns workflow name and its description
(= (workflow-list-available)
   (let*  ( ($base (instructionsDir))
            ($dirs (directory-dirs $base)))
        (collect-description $dirs $base)))

;; re-reads available workflows into the prompt
(= (workflow-refresh-list)
   (let $text (join (newline) (cons-atom "Available workflows: " (workflow-list-available)))
     (progn
       (remove-prompt-extension workflows-available)
       (add-prompt-extension workflows-available $text))))

;; collects workflow description from description.txt
(= (collect-description () $base) ())
(= (collect-description (cons $first $tail) $base)
   (let*  (($path  (joinPath ($base $first "description.txt")))
           ($rest (collect-description $tail $base)))
     (if (and (exists-file $path) (not (workflow-symlink $path)))
       (cons-atom (strings-concat ($first ": " (read-file $path))) $rest)
       $rest)))

( = (directory-files $dir)
   (progn (translatePredicate (directory_files $dir $files))
          $files)
)

( = (directory-dirs $dir)
  (let $f (directory-files $dir)
       (filter-dirs  $f $dir)
   )
)

(= (filter-dirs () $dir) ())
(= (filter-dirs (cons $head $tail) $dir)
   (progn (translatePredicate (atom_string $head $first))
          (let* (
                 ($fullpath (joinPath ($dir $first)))
                 ($rest     (filter-dirs $tail $dir)))
            (if (not (valid-file-or-folder-name $first))
              $rest
              (if (and (exists-directory $fullpath) (not (workflow-symlink $fullpath)))
                (cons-atom $first $rest)
                $rest))
            )
          )
   )
