;;; symphony-rpc.el --- JSON-RPC helpers for Symphony -*- lexical-binding: t; -*-

;; Copyright (C) 2026

;; Author: Symphony Contributors
;; Version: 0.1.0
;; Package-Requires: ((emacs "28.1"))

;;; Commentary:

;; Minimal helpers to produce and parse line-delimited JSON-RPC messages.

;;; Code:

(require 'cl-lib)
(require 'json)

(defvar symphony-rpc--next-id 0
  "Monotonic id counter for outbound JSON-RPC requests.")

(defun symphony-rpc-next-id ()
  "Return the next JSON-RPC request id."
  (cl-incf symphony-rpc--next-id))

(defun symphony-rpc-build-request (method &optional params)
  "Build a JSON-RPC request payload for METHOD and PARAMS."
  `((jsonrpc . "2.0")
    (id . ,(symphony-rpc-next-id))
    (method . ,method)
    (params . ,(or params (list)))))

(defun symphony-rpc-encode-line (message)
  "Encode MESSAGE as line-delimited JSON."
  (concat (json-encode message) "\n"))

(defun symphony-rpc-parse-line (line)
  "Parse one LINE of JSON into an alist."
  (let ((json-array-type 'list)
        (json-object-type 'alist)
        (json-key-type 'symbol)
        (json-null nil))
    (json-read-from-string line)))

(provide 'symphony-rpc)

;;; symphony-rpc.el ends here
