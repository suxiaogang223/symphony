;;; symphony-rpc-test.el --- JSON-RPC helper tests -*- lexical-binding: t; -*-

(require 'symphony-test-helper)
(require 'subr-x)

(ert-deftest symphony-rpc-build-and-parse-round-trip ()
  (let* ((symphony-rpc--next-id 0)
         (request (symphony-rpc-build-request
                   "initialize"
                   '((rootUri . "file:///tmp/project"))))
         (encoded (symphony-rpc-encode-line request))
         (parsed (symphony-rpc-parse-line (string-trim-right encoded))))
    (should (equal (alist-get 'jsonrpc parsed) "2.0"))
    (should (= (alist-get 'id parsed) 1))
    (should (equal (alist-get 'method parsed) "initialize"))
    (should (equal (alist-get 'rootUri (alist-get 'params parsed))
                   "file:///tmp/project"))))
