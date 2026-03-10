;;; symphony-models.el --- Core data models for Symphony  -*- lexical-binding: t; -*-

;; Copyright (C) 2026

;; Author: Symphony Contributors
;; Version: 0.1.0
;; Package-Requires: ((emacs "28.1"))
;; Keywords: tools, processes

;;; Commentary:

;; EIEIO models and generic interfaces shared across the Symphony package.

;;; Code:

(require 'cl-generic)
(require 'eieio)
(require 'seq)

(defclass symphony-issue ()
  ((id :initarg :id
       :initform ""
       :type string
       :accessor symphony-issue-id
       :documentation "Stable tracker-side issue id.")
   (title :initarg :title
          :initform ""
          :type string
          :accessor symphony-issue-title
          :documentation "Human readable issue title.")
   (description :initarg :description
                :initform ""
                :type string
                :accessor symphony-issue-description
                :documentation "Full issue description.")
   (state :initarg :state
          :initform "todo"
          :type string
          :accessor symphony-issue-state
          :documentation "Current tracker state.")
   (priority :initarg :priority
             :initform 0
             :type integer
             :accessor symphony-issue-priority
             :documentation "Lower values are higher priority."))
  "Represents a tracker issue handled by Symphony.")

(defclass symphony-tracker ()
  ((name :initarg :name
         :initform "tracker"
         :type string
         :accessor symphony-tracker-name))
  "Base class for issue tracker backends.")

(cl-defgeneric symphony-tracker-fetch-issues (tracker)
  "Return pending issues as a list of `symphony-issue' from TRACKER.")

(cl-defgeneric symphony-tracker-transition-issue (tracker issue-id state)
  "Move ISSUE-ID in TRACKER to STATE.")

(cl-defgeneric symphony-tracker-issue-completed-p (tracker issue-id)
  "Return non-nil when ISSUE-ID is complete in TRACKER.")

(defclass symphony-session ()
  ((id :initarg :id
       :initform ""
       :type string
       :accessor symphony-session-id)
   (issue :initarg :issue
          :initform nil
          :type (or null symphony-issue)
          :accessor symphony-session-issue)
   (workspace :initarg :workspace
              :initform ""
              :type string
              :accessor symphony-session-workspace)
   (buffer :initarg :buffer
           :initform nil
           :accessor symphony-session-buffer)
   (process :initarg :process
            :initform nil
            :accessor symphony-session-process)
   (status :initarg :status
           :initform 'pending
           :type symbol
           :accessor symphony-session-status)
   (created-at :initarg :created-at
               :initform (current-time)
               :accessor symphony-session-created-at)
   (started-at :initarg :started-at
               :initform nil
               :accessor symphony-session-started-at)
   (metadata :initarg :metadata
             :initform nil
             :accessor symphony-session-metadata))
  "Represents one running or completed agent session.")

(defvar symphony--sessions nil
  "In-memory list of active and completed `symphony-session' objects.")

(defun symphony-register-session (session)
  "Add SESSION to the global session list."
  (setq symphony--sessions (cons session (delq session symphony--sessions)))
  session)

(defun symphony-unregister-session (session)
  "Remove SESSION from the global session list."
  (setq symphony--sessions (delq session symphony--sessions))
  session)

(defun symphony-list-sessions ()
  "Return all known sessions."
  (copy-sequence symphony--sessions))

(defun symphony-find-session (session-id)
  "Find session by SESSION-ID."
  (seq-find (lambda (session)
              (string= (symphony-session-id session) session-id))
            symphony--sessions))

(provide 'symphony-models)

;;; symphony-models.el ends here
