;;; symphony.el --- Orchestrator for autonomous coding agents -*- lexical-binding: t; -*-

;; Copyright (C) 2026

;; Author: Symphony Contributors
;; Version: 0.1.0
;; Package-Requires: ((emacs "28.1"))
;; Keywords: tools, processes

;;; Commentary:

;; Symphony orchestrates coding agents from Emacs.
;; This initial implementation provides:
;; - WORKFLOW.md parsing
;; - session lifecycle management
;; - a non-blocking poll loop
;; - line-delimited JSON-RPC request transport
;; - a status dashboard

;;; Code:

(require 'cl-lib)
(require 'json)
(require 'seq)
(require 'subr-x)

(require 'symphony-dashboard)
(require 'symphony-models)
(require 'symphony-rpc)
(require 'symphony-workflow)

(defgroup symphony nil
  "Symphony agent orchestration."
  :group 'tools)

(defcustom symphony-default-agent-command nil
  "Fallback agent command when WORKFLOW.md does not specify `agent`."
  :type '(choice (const :tag "Unset" nil) string)
  :group 'symphony)

(defcustom symphony-workspace-root
  (expand-file-name "symphony-workspaces/" temporary-file-directory)
  "Directory where isolated session workspaces are created."
  :type 'directory
  :group 'symphony)

(defcustom symphony-auto-open-dashboard t
  "Open dashboard automatically when starting Symphony."
  :type 'boolean
  :group 'symphony)

(defvar symphony-issue-tracker nil
  "Issue tracker backend instance (subclass of `symphony-tracker`).
When nil, only manually queued issues are dispatched.")

(defvar symphony--workflow nil
  "Parsed workflow plist currently used by the poll loop.")

(defvar symphony--poll-timer nil
  "Timer used for non-blocking orchestration.")

(defvar symphony--queued-issues nil
  "Manual issue queue for bootstrapping without tracker integration.")

(cl-defmethod symphony-tracker-fetch-issues ((_tracker symphony-tracker))
  "Default tracker implementation."
  nil)

(cl-defmethod symphony-tracker-transition-issue ((_tracker symphony-tracker) _issue-id _state)
  "Default tracker implementation."
  nil)

(cl-defmethod symphony-tracker-issue-completed-p ((_tracker symphony-tracker) _issue-id)
  "Default tracker implementation."
  nil)

(defun symphony--session-buffer-name (session-id)
  "Build log buffer name for SESSION-ID."
  (format "*Symphony Session %s*" session-id))

(defun symphony--ensure-workspace-root ()
  "Create workspace root if needed."
  (make-directory symphony-workspace-root t))

(defun symphony--make-session-id (issue-id)
  "Build a session id from ISSUE-ID and current timestamp."
  (format "%s-%s"
          (replace-regexp-in-string "[^[:alnum:]_-]" "-" issue-id)
          (format-time-string "%Y%m%d%H%M%S")))

(defun symphony--create-workspace (session-id)
  "Create and return workspace path for SESSION-ID."
  (symphony--ensure-workspace-root)
  (let ((workspace (expand-file-name session-id symphony-workspace-root)))
    (make-directory workspace t)
    workspace))

(defun symphony--session-metadata-get (session key &optional default)
  "Get SESSION metadata KEY or DEFAULT."
  (if (plist-member (symphony-session-metadata session) key)
      (plist-get (symphony-session-metadata session) key)
    default))

(defun symphony--session-metadata-put (session key value)
  "Store VALUE for KEY in SESSION metadata."
  (setf (symphony-session-metadata session)
        (plist-put (symphony-session-metadata session) key value)))

(defun symphony--render-template (template issue)
  "Render TEMPLATE with ISSUE fields."
  (let ((pairs `(("{{issue_id}}" . ,(symphony-issue-id issue))
                 ("{{issue_title}}" . ,(symphony-issue-title issue))
                 ("{{issue_description}}" . ,(symphony-issue-description issue))
                 ("{{issue_state}}" . ,(symphony-issue-state issue)))))
    (seq-reduce (lambda (acc pair)
                  (replace-regexp-in-string (regexp-quote (car pair))
                                            (cdr pair)
                                            acc
                                            'fixedcase
                                            'literal))
                pairs
                template)))

(defun symphony--resolve-agent-command (issue)
  "Resolve runnable agent command for ISSUE."
  (let* ((raw-command (or (plist-get symphony--workflow :agent)
                          symphony-default-agent-command)))
    (unless (and raw-command (not (string-empty-p raw-command)))
      (user-error "No agent command configured (set `agent` in WORKFLOW.md or `symphony-default-agent-command`)"))
    (split-string-and-unquote (symphony--render-template raw-command issue) t)))

(defun symphony--workflow-hook (name issue workspace)
  "Run hook NAME from workflow for ISSUE in WORKSPACE."
  (let* ((hooks (plist-get symphony--workflow :hooks))
         (hook-command (alist-get name hooks)))
    (when (and (stringp hook-command) (not (string-empty-p hook-command)))
      (let ((default-directory workspace))
        (shell-command (symphony--render-template hook-command issue))))))

(defun symphony--build-turn-prompt (issue)
  "Build turn prompt for ISSUE."
  (let ((template (plist-get symphony--workflow :prompt-template)))
    (if (string-empty-p template)
        (symphony-issue-description issue)
      (symphony--render-template template issue))))

(defun symphony--workspace-uri (workspace)
  "Convert WORKSPACE path to file URI."
  (concat "file://" (expand-file-name workspace)))

(defun symphony--send-request (session method &optional params)
  "Send JSON-RPC METHOD/PARAMS to SESSION process."
  (let ((process (symphony-session-process session)))
    (unless (process-live-p process)
      (user-error "Session process is not running"))
    (process-send-string
     process
     (symphony-rpc-encode-line
      (symphony-rpc-build-request method params)))))

(defun symphony--dispatch-initialize-sequence (session)
  "Send the standard Symphony initialize/thread/turn request sequence."
  (let* ((issue (symphony-session-issue session))
         (workspace (symphony-session-workspace session))
         (prompt (symphony--build-turn-prompt issue)))
    (symphony--send-request
     session
     "initialize"
     `((rootUri . ,(symphony--workspace-uri workspace))))
    (symphony--send-request
     session
     "thread/start"
     `((issueId . ,(symphony-issue-id issue))
       (title . ,(symphony-issue-title issue))))
    (symphony--send-request
     session
     "turn/start"
     `((prompt . ,prompt)))))

(defun symphony--process-filter (session chunk)
  "Handle process output CHUNK from SESSION."
  (let ((buffer (symphony-session-buffer session)))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (goto-char (point-max))
        (insert chunk))))
  (let* ((pending (concat (symphony--session-metadata-get session :pending-json "") chunk))
         (lines (split-string pending "\n"))
         (new-pending (if (string-suffix-p "\n" pending) "" (car (last lines)))))
    (symphony--session-metadata-put session :pending-json new-pending)
    (dolist (line (if (string-empty-p new-pending) lines (butlast lines)))
      (let ((trimmed (string-trim line)))
        (when (and (not (string-empty-p trimmed))
                   (string-prefix-p "{" trimmed))
          (condition-case nil
              (symphony--handle-rpc-message session (symphony-rpc-parse-line trimmed))
            (error nil)))))))

(defun symphony--handle-rpc-message (session message)
  "Apply state transitions for JSON-RPC MESSAGE from SESSION."
  (pcase (alist-get 'method message)
    ("turn/completed"
     (setf (symphony-session-status session) 'completed))
    ("turn/failed"
     (setf (symphony-session-status session) 'failed))
    (_ nil)))

(defun symphony--process-sentinel (session _process _event)
  "Update SESSION state after process events."
  (if (process-live-p (symphony-session-process session))
      (setf (symphony-session-status session) 'running)
    (unless (memq (symphony-session-status session) '(completed failed))
      (setf (symphony-session-status session) 'stopped))))

(defun symphony-start-session (issue)
  "Start an agent process for ISSUE and return created session."
  (let* ((session-id (symphony--make-session-id (symphony-issue-id issue)))
         (workspace (symphony--create-workspace session-id))
         (command (symphony--resolve-agent-command issue))
         (buffer (get-buffer-create (symphony--session-buffer-name session-id)))
         (session (symphony-session :id session-id
                                    :issue issue
                                    :workspace workspace
                                    :buffer buffer
                                    :status 'starting)))
    (with-current-buffer buffer
      (setq default-directory workspace))
    (symphony--workflow-hook 'after-create issue workspace)
    (symphony--workflow-hook 'before-run issue workspace)
    (let ((default-directory workspace))
      (setf (symphony-session-process session)
            (make-process
             :name (format "symphony-%s" session-id)
             :buffer buffer
             :noquery t
             :command command
             :filter (lambda (_process chunk)
                       (symphony--process-filter session chunk))
             :sentinel (lambda (process event)
                         (symphony--process-sentinel session process event)))))
    (setf (symphony-session-status session) 'running
          (symphony-session-started-at session) (current-time))
    (symphony-register-session session)
    (symphony--dispatch-initialize-sequence session)
    session))

(defun symphony--fetch-pending-issues ()
  "Get candidate issues from tracker or manual queue."
  (if (and symphony-issue-tracker
           (object-of-class-p symphony-issue-tracker 'symphony-tracker))
      (symphony-tracker-fetch-issues symphony-issue-tracker)
    (copy-sequence symphony--queued-issues)))

(defun symphony--running-session-count ()
  "Count currently running sessions."
  (seq-count (lambda (session)
               (memq (symphony-session-status session) '(starting running)))
             (symphony-list-sessions)))

(defun symphony--session-exists-for-issue-p (issue-id)
  "Return non-nil when ISSUE-ID already has a session."
  (seq-some (lambda (session)
              (let ((issue (symphony-session-issue session)))
                (and (object-of-class-p issue 'symphony-issue)
                     (string= (symphony-issue-id issue) issue-id))))
            (symphony-list-sessions)))

(defun symphony--remove-manual-issue (issue-id)
  "Remove ISSUE-ID from manual queue."
  (setq symphony--queued-issues
        (seq-remove (lambda (issue)
                      (string= (symphony-issue-id issue) issue-id))
                    symphony--queued-issues)))

(defun symphony--dispatch-issues ()
  "Dispatch issues until configured concurrency is reached."
  (let* ((concurrency (max 1 (or (plist-get symphony--workflow :concurrency) 1)))
         (capacity (- concurrency (symphony--running-session-count))))
    (when (> capacity 0)
      (let* ((issues (symphony--fetch-pending-issues))
             (candidates
              (seq-remove (lambda (issue)
                            (symphony--session-exists-for-issue-p (symphony-issue-id issue)))
                          (sort (copy-sequence issues)
                                (lambda (a b)
                                  (< (symphony-issue-priority a)
                                     (symphony-issue-priority b)))))))
        (dolist (issue (seq-take candidates capacity))
          (symphony-start-session issue)
          (unless symphony-issue-tracker
            (symphony--remove-manual-issue (symphony-issue-id issue))))))))

(defun symphony--reconcile-sessions ()
  "Reconcile local session state with process status/tracker status."
  (dolist (session (symphony-list-sessions))
    (let* ((issue (symphony-session-issue session))
           (issue-id (and (object-of-class-p issue 'symphony-issue)
                          (symphony-issue-id issue)))
           (proc (symphony-session-process session)))
      (when (and (memq (symphony-session-status session) '(starting running))
                 (not (process-live-p proc)))
        (setf (symphony-session-status session) 'stopped))
      (when (and symphony-issue-tracker issue-id
                 (symphony-tracker-issue-completed-p symphony-issue-tracker issue-id)
                 (process-live-p proc))
        (delete-process proc)
        (setf (symphony-session-status session) 'cancelled)))))

(defun symphony--poll ()
  "One orchestration tick."
  (when symphony--workflow
    (condition-case err
        (progn
          (symphony--reconcile-sessions)
          (symphony--dispatch-issues)
          (when (get-buffer symphony-status-buffer-name)
            (with-current-buffer symphony-status-buffer-name
              (symphony-status-refresh)
              (tabulated-list-print t))))
      (error
       (message "Symphony poll failed: %s" (error-message-string err))))))

;;;###autoload
(defun symphony-start (&optional directory)
  "Start orchestration using WORKFLOW.md in DIRECTORY."
  (interactive)
  (setq symphony--workflow (symphony-workflow-load (or directory default-directory)))
  (symphony-stop)
  (let ((interval (max 1 (or (plist-get symphony--workflow :poll-interval) 60))))
    (setq symphony--poll-timer (run-at-time 0 interval #'symphony--poll)))
  (when symphony-auto-open-dashboard
    (symphony-status))
  (message "Symphony started with poll interval %ss" (plist-get symphony--workflow :poll-interval)))

;;;###autoload
(defun symphony-stop ()
  "Stop orchestration loop and running session processes."
  (interactive)
  (when (timerp symphony--poll-timer)
    (cancel-timer symphony--poll-timer)
    (setq symphony--poll-timer nil))
  (dolist (session (symphony-list-sessions))
    (let ((proc (symphony-session-process session)))
      (when (process-live-p proc)
        (delete-process proc))
      (unless (memq (symphony-session-status session) '(completed failed))
        (setf (symphony-session-status session) 'stopped))))
  (message "Symphony stopped"))

;;;###autoload
(defun symphony-reset ()
  "Stop all activity and clear in-memory state."
  (interactive)
  (symphony-stop)
  (setq symphony--queued-issues nil
        symphony--sessions nil))

;;;###autoload
(defun symphony-queue-issue (id title description &optional priority state)
  "Queue an issue manually (ID TITLE DESCRIPTION PRIORITY STATE)."
  (interactive
   (list (read-string "Issue id: ")
         (read-string "Issue title: ")
         (read-string "Issue description: ")
         (read-number "Priority (default 0): " 0)
         (read-string "State (default todo): " "todo")))
  (let ((issue (symphony-issue :id id
                               :title title
                               :description description
                               :priority (or priority 0)
                               :state (or state "todo"))))
    (push issue symphony--queued-issues)
    (message "Queued issue %s" id)))

;;;###autoload
(defun symphony-open-session-log (session-id)
  "Open log buffer for SESSION-ID."
  (interactive
   (list (completing-read
          "Session: "
          (mapcar #'symphony-session-id (symphony-list-sessions))
          nil t)))
  (let ((session (symphony-find-session session-id)))
    (unless session
      (user-error "Unknown session: %s" session-id))
    (pop-to-buffer (symphony-session-buffer session))))

(provide 'symphony)

;;; symphony.el ends here
