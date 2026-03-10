;;; symphony-test-helper.el --- Test bootstrap -*- lexical-binding: t; -*-

(add-to-list 'load-path (expand-file-name ".." (file-name-directory load-file-name)))

(require 'ert)
(require 'symphony)

(provide 'symphony-test-helper)
