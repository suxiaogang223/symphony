;;; symphony-workflow.el --- WORKFLOW.md parsing helpers -*- lexical-binding: t; -*-

;; Copyright (C) 2026

;; Author: Symphony Contributors
;; Version: 0.1.0
;; Package-Requires: ((emacs "28.1"))

;;; Commentary:

;; Reads repository-specific configuration from WORKFLOW.md YAML frontmatter.

;;; Code:

(require 'cl-lib)
(require 'subr-x)

(defconst symphony-workflow-file-name "WORKFLOW.md"
  "Default workflow definition file name.")

(defun symphony-workflow-load (&optional directory)
  "Load and parse WORKFLOW.md from DIRECTORY.
Returns a plist with normalized keys."
  (let* ((root (file-name-as-directory (or directory default-directory)))
         (path (expand-file-name symphony-workflow-file-name root)))
    (unless (file-exists-p path)
      (user-error "No %s found in %s" symphony-workflow-file-name root))
    (with-temp-buffer
      (insert-file-contents path)
      (let* ((parsed (symphony-workflow--extract-parts (buffer-string)))
             (frontmatter (car parsed))
             (prompt-template (cdr parsed))
             (config (symphony-workflow--parse-frontmatter frontmatter)))
        (list :path path
              :root root
              :agent (alist-get 'agent config)
              :poll-interval (or (alist-get 'poll-interval config) 60)
              :concurrency (or (alist-get 'concurrency config) 1)
              :hooks (alist-get 'hooks config)
              :prompt-template (string-trim prompt-template))))))

(defun symphony-workflow--extract-parts (content)
  "Split CONTENT into (FRONTMATTER . BODY)."
  (let ((lines (split-string content "\n")))
    (if (and lines (string= (car lines) "---"))
        (let ((end-index (cl-position "---" lines :start 1 :test #'string=)))
          (unless end-index
            (user-error "Invalid WORKFLOW.md frontmatter: missing closing ---"))
          (cons (mapconcat #'identity (cl-subseq lines 1 end-index) "\n")
                (mapconcat #'identity (cl-subseq lines (1+ end-index)) "\n")))
      (cons "" content))))

(defun symphony-workflow--parse-frontmatter (text)
  "Parse frontmatter TEXT into an alist."
  (let ((lines (split-string text "\n"))
        (result nil)
        current-map-key
        current-map)
    (dolist (line lines)
      (let ((trimmed-right (replace-regexp-in-string "[ \t]+$" "" line)))
        (cond
         ((or (string-empty-p (string-trim trimmed-right))
              (string-prefix-p "#" (string-trim-left trimmed-right)))
          nil)
         ((string-match-p "^[^[:space:]].*:" trimmed-right)
          (when current-map-key
            (push (cons current-map-key (nreverse current-map)) result)
            (setq current-map-key nil
                  current-map nil))
          (pcase-let* ((`(,key . ,value)
                        (symphony-workflow--split-key-value trimmed-right))
                       (normalized-key (symphony-workflow--normalize-key key))
                       (trimmed-value (string-trim value)))
            (if (string-empty-p trimmed-value)
                (setq current-map-key normalized-key
                      current-map nil)
              (push (cons normalized-key
                          (symphony-workflow--parse-scalar trimmed-value))
                    result))))
         ((and current-map-key (string-match-p "^[[:space:]]+[^[:space:]].*:" trimmed-right))
          (let* ((entry (string-trim-left trimmed-right))
                 (kv (symphony-workflow--split-key-value entry))
                 (sub-key (symphony-workflow--normalize-key (car kv)))
                 (sub-value (symphony-workflow--parse-scalar (string-trim (cdr kv)))))
            (push (cons sub-key sub-value) current-map)))
         (t
          (user-error "Unsupported WORKFLOW frontmatter line: %s" line)))))
    (when current-map-key
      (push (cons current-map-key (nreverse current-map)) result))
    (nreverse result)))

(defun symphony-workflow--split-key-value (line)
  "Split LINE into (KEY . VALUE)."
  (when (string-match "\\`\\([^:]+\\):\\(.*\\)\\'" line)
    (cons (match-string 1 line)
          (match-string 2 line))))

(defun symphony-workflow--normalize-key (key)
  "Convert yaml KEY string to a canonical symbol."
  (intern (replace-regexp-in-string "_" "-" (string-trim key))))

(defun symphony-workflow--parse-scalar (value)
  "Parse scalar yaml VALUE into an Elisp value."
  (cond
   ((string-match-p "\\`[+-]?[0-9]+\\'" value)
    (string-to-number value))
   ((member value '("true" "false"))
    (string= value "true"))
   ((or (and (string-prefix-p "\"" value) (string-suffix-p "\"" value))
        (and (string-prefix-p "'" value) (string-suffix-p "'" value)))
    (substring value 1 -1))
   (t value)))

(provide 'symphony-workflow)

;;; symphony-workflow.el ends here
