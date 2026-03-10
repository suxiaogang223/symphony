;;; symphony-workflow-test.el --- Workflow parser tests -*- lexical-binding: t; -*-

(require 'symphony-test-helper)
(require 'subr-x)

(ert-deftest symphony-workflow-load-parses-frontmatter-and-body ()
  (let* ((temp-dir (make-temp-file "symphony-workflow-" t))
         (default-directory temp-dir)
         (workflow-path (expand-file-name "WORKFLOW.md" temp-dir))
         (content
          (string-join
           '("---"
             "agent: codex-app-server"
             "poll_interval: 30"
             "concurrency: 2"
             "hooks:"
             "  after_create: \"npm install\""
             "  before_run: \"git checkout -b symphony/{{issue_id}}\""
             "---"
             ""
             "Solve issue:"
             "{{issue_description}}")
           "\n")))
    (unwind-protect
        (progn
          (with-temp-file workflow-path
            (insert content))
          (let ((workflow (symphony-workflow-load temp-dir)))
            (should (string= (plist-get workflow :agent) "codex-app-server"))
            (should (= (plist-get workflow :poll-interval) 30))
            (should (= (plist-get workflow :concurrency) 2))
            (should (equal (alist-get 'after-create (plist-get workflow :hooks))
                           "npm install"))
            (should (string-match-p "{{issue_description}}"
                                    (plist-get workflow :prompt-template)))))
      (delete-directory temp-dir t))))
