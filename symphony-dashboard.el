;;; symphony-dashboard.el --- Session status dashboard -*- lexical-binding: t; -*-

;; Copyright (C) 2026

;; Author: Symphony Contributors
;; Version: 0.1.0
;; Package-Requires: ((emacs "28.1"))

;;; Commentary:

;; Tabulated list UI for active Symphony sessions.

;;; Code:

(require 'tabulated-list)
(require 'symphony-models)

(defcustom symphony-status-buffer-name "*Symphony Status*"
  "Buffer name for Symphony status dashboard."
  :type 'string
  :group 'symphony)

(define-derived-mode symphony-status-mode tabulated-list-mode "Symphony-Status"
  "Major mode for viewing Symphony sessions."
  (setq tabulated-list-format [("Session" 20 t)
                               ("State" 12 t)
                               ("Issue" 36 t)
                               ("Workspace" 32 t)])
  (setq tabulated-list-padding 2)
  (add-hook 'tabulated-list-revert-hook #'symphony-status-refresh nil t)
  (tabulated-list-init-header))

(defun symphony-status-refresh ()
  "Refresh dashboard entries."
  (setq tabulated-list-entries (symphony-status--entries)))

(defun symphony-status--entries ()
  "Build tabulated list rows for all sessions."
  (mapcar (lambda (session)
            (let* ((issue (symphony-session-issue session))
                   (issue-title (if (object-of-class-p issue 'symphony-issue)
                                    (symphony-issue-title issue)
                                  "n/a")))
              (list session
                    (vector
                     (symphony-session-id session)
                     (symbol-name (symphony-session-status session))
                     issue-title
                     (symphony-session-workspace session)))))
          (symphony-list-sessions)))

;;;###autoload
(defun symphony-status ()
  "Open the Symphony status dashboard."
  (interactive)
  (let ((buffer (get-buffer-create symphony-status-buffer-name)))
    (with-current-buffer buffer
      (symphony-status-mode)
      (symphony-status-refresh)
      (tabulated-list-print t))
    (pop-to-buffer buffer)))

(provide 'symphony-dashboard)

;;; symphony-dashboard.el ends here
