;;; latex-index-pulldown.el --- Table-of-contents pulldown menu for LaTeX documents -*- lexical-binding: t; -*-

;; Copyright (C) 2026 Blaine Mooers

;; Author: Blaine Mooers
;; Version: 0.1.0
;; Package-Requires: ((emacs "28.1"))
;; Keywords: tex, convenience, mouse
;; URL: https://github.com/MooersLab/latex-index-pulldown-el

;; This file is not part of GNU Emacs.

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; This package builds a table-of-contents pulldown menu for the LaTeX
;; document in the current buffer.  The menu lists the sectioning
;; commands (\part through \subparagraph), the figures, and the tables
;; of the whole document, following \input, \include and \subfile into
;; the chapter files.  Choosing an entry jumps to it.
;;
;; The public entry points are:
;;
;;   `latex-index-pulldown-collect'  returns a flat list of entries.
;;   `latex-index-pulldown-tree'     nests that list by section level.
;;   `latex-index-pulldown-keymap'   builds the menu as a keymap.
;;   `latex-index-pulldown-popup'    pops the menu up at point or mouse.
;;   `latex-index-pulldown-jump'     visits one entry.
;;   `latex-index-pulldown-mode'     puts the menu in the menu bar and
;;                                   the right-click context menu.
;;
;; To turn the menu on in every AUCTeX buffer, use `TeX-mode-hook',
;; which also covers files that AUCTeX opens in plain TeX mode, such
;; as a file that holds only \include lines:
;;
;;   (add-hook 'TeX-mode-hook #'latex-index-pulldown-mode)
;;
;; Each entry is a plist with these keys:
;;
;;   :type   one of `section', `figure', `table' or `file'; a `file'
;;           entry opens an included file that has no headings
;;   :level  0 for \part, 1 for \chapter, ... 6 for \subparagraph;
;;           figures and tables carry the level of the heading that
;;           encloses them plus one
;;   :command the LaTeX command or environment name, e.g. "section"
;;   :starred t for \section* and friends
;;   :title  the cleaned title or caption text
;;   :label  the first \label found with the heading or float, or nil
;;   :file   the absolute file name that holds the entry
;;   :pos    the buffer position of the command in that file
;;   :line   the line number of the command in that file

;;; Code:

(require 'cl-lib)
(require 'subr-x)

(defgroup latex-index-pulldown nil
  "Table-of-contents pulldown menu for LaTeX documents."
  :group 'tex
  :prefix "latex-index-pulldown-")

(defcustom latex-index-pulldown-section-levels
  '(("part" . 0)
    ("chapter" . 1)
    ("section" . 2)
    ("subsection" . 3)
    ("subsubsection" . 4)
    ("paragraph" . 5)
    ("subparagraph" . 6))
  "Alist of sectioning commands and their nesting levels.
Smaller numbers nest outside larger ones.  Remove an entry to leave
that command out of the menu."
  :type '(alist :key-type string :value-type integer))

(defcustom latex-index-pulldown-figure-environments
  '("figure" "figure*" "wrapfigure" "sidewaysfigure" "SCfigure")
  "Environments whose captions are listed as figures."
  :type '(repeat string))

(defcustom latex-index-pulldown-table-environments
  '("table" "table*" "wraptable" "sidewaystable" "SCtable" "longtable")
  "Environments whose captions are listed as tables."
  :type '(repeat string))

(defcustom latex-index-pulldown-verbatim-environments
  '("verbatim" "verbatim*" "Verbatim" "Verbatim*" "BVerbatim" "LVerbatim"
    "lstlisting" "minted" "comment" "filecontents" "filecontents*"
    "alltt" "tcblisting")
  "Environments whose contents are skipped while scanning.
Sectioning commands, floats and \\end{document} inside them are
code samples, not part of the outline."
  :type '(repeat string))

(defcustom latex-index-pulldown-include-commands
  '("input" "include" "subfile")
  "Commands whose file argument is followed into another file."
  :type '(repeat string))

(defcustom latex-index-pulldown-follow-includes t
  "When non-nil, follow `latex-index-pulldown-include-commands'."
  :type 'boolean)

(defcustom latex-index-pulldown-search-parent-levels 4
  "How many parent directories to search for an included file.
LaTeX resolves \\include paths against the directory where the
document is compiled, which is often above the file being edited.
When an included file is not found next to the master file or the
including file, the parents of those directories are tried, up to
this many levels."
  :type 'integer)

(defcustom latex-index-pulldown-show-files 'empty
  "Which included files get a menu item that opens the file.
`empty' adds an item only for an included file that contributes no
headings, figures or tables, such as an empty template, so that it
can still be reached from the menu.  `all' adds an item for every
included file, and nil adds none.  The item appears where the file
is included, under the heading that precedes the include command."
  :type '(choice (const :tag "Files with no headings" empty)
                 (const :tag "Every included file" all)
                 (const :tag "None" nil)))

(defcustom latex-index-pulldown-max-depth 10
  "Maximum nesting depth of included files to follow."
  :type 'integer)

(defcustom latex-index-pulldown-show-parents t
  "When non-nil, the menu offers items that move up to parent files.
A \"Parent:\" item jumps to the \\include or \\input line, in the
file that includes the current file.  A \"Master:\" item jumps to the
top file of the document, when that is not the parent.  The parent
is found among the .tex files in the folder of the current file and
in up to `latex-index-pulldown-search-parent-levels' parent folders."
  :type 'boolean)

(defcustom latex-index-pulldown-float-placement 'both
  "Where figures and tables appear in the menu.
`inline' lists each figure and table under the heading that holds
it.  `separate' gathers them into \"List of Figures\" and \"List of
Tables\" submenus at the bottom of the menu.  `both' does both, and
nil leaves them out."
  :type '(choice (const :tag "Under their headings" inline)
                 (const :tag "In separate lists" separate)
                 (const :tag "Both" both)
                 (const :tag "Leave them out" nil)))

(defcustom latex-index-pulldown-title-width 60
  "Longest menu label, in characters, before the title is truncated."
  :type 'integer)

(defcustom latex-index-pulldown-float-prefixes
  '((figure . "Fig: ") (table . "Tab: ") (file . "File: ")
    (parent . "Parent: ") (master . "Master: "))
  "Text put before figures, tables and included files in the menu."
  :type '(alist :key-type symbol :value-type string))

(defcustom latex-index-pulldown-menu-title "TOC"
  "Title of the pulldown menu."
  :type 'string)

(defcustom latex-index-pulldown-after-jump-hook nil
  "Hook run after `latex-index-pulldown-jump' moves point."
  :type 'hook)

(defcustom latex-index-pulldown-context-menu-title "Table of Contents"
  "Label of the submenu added to the right-click context menu."
  :type 'string)

(defcustom latex-index-pulldown-context-menu-position 'top
  "Where the table of contents goes in the right-click menu.
`top' puts it first and `bottom' puts it last."
  :type '(choice (const top) (const bottom)))

(defcustom latex-index-pulldown-enable-context-menu-mode t
  "When non-nil, turning on the minor mode also turns on `context-menu-mode'.
The right-click menu only appears while `context-menu-mode' is on."
  :type 'boolean)

;;;; Entries

(cl-defun latex-index-pulldown--make-entry
    (&key type level command starred title label file (pos 1) (line 1))
  "Return an entry plist built from the keyword arguments.
TYPE, LEVEL, COMMAND, STARRED, TITLE, LABEL, FILE, POS and LINE fill
the keys described in the Commentary.  POS and LINE default to 1,
the start of FILE."
  (list :type type
        :level level
        :command command
        :starred starred
        :title title
        :label label
        :file file
        :pos pos
        :line line))

(defun latex-index-pulldown--float-p (entry)
  "Return non-nil when ENTRY is a figure or a table."
  (memq (plist-get entry :type) '(figure table)))

;;;; Small helpers

(defconst latex-index-pulldown--label-regexp "\\\\label[ \t]*{\\([^}]*\\)}"
  "Regexp for \\label{...}; group 1 is the label.")

(defun latex-index-pulldown--end-regexp (env)
  "Return a regexp that matches \\end{ENV}."
  (concat "\\\\end[ \t]*{" (regexp-quote env) "}"))

(defun latex-index-pulldown--in-comment-p (&optional pos)
  "Return non-nil when POS (default point) follows an unescaped %.
Only the current line is examined, which matches how TeX treats
comments."
  (save-excursion
    (when pos (goto-char pos))
    (let ((limit (point))
          (found nil))
      (beginning-of-line)
      (while (and (not found)
                  (re-search-forward "\\(\\\\*\\)%" limit t))
        ;; An even number of backslashes before % means the % is live.
        (when (cl-evenp (length (match-string 1)))
          (setq found t)))
      found)))

(defun latex-index-pulldown--read-group (open close)
  "Read the balanced group at point, opened by the character OPEN.
CLOSE is the matching closing character.  Return the text between
the delimiters and leave point after CLOSE.  Return nil and leave
point unchanged when point is not at OPEN or the group is unbalanced.
Braces nested inside the group are balanced as well, and characters
escaped with a backslash are skipped."
  (when (eq (char-after) open)
    (let ((start (point))
          (depth 0)
          (brace 0)
          (done nil))
      (forward-char 1)
      (while (and (not done) (not (eobp)))
        (let ((c (char-after)))
          (cond
           ((eq c ?\\) (forward-char 1))
           ((eq c ?%)
            ;; A comment runs to the end of the line.
            (end-of-line)
            (backward-char 1))
           ;; Inside [...], count braces so that a ] within {...}
           ;; does not close the group.
           ((and (eq c ?{) (not (eq open ?{))) (cl-incf brace))
           ((and (eq c ?}) (not (eq close ?})) (> brace 0)) (cl-decf brace))
           ((and (eq c open) (= brace 0)) (cl-incf depth))
           ((and (eq c close) (= brace 0))
            (if (= depth 0)
                (setq done t)
              (cl-decf depth)))))
        (forward-char 1))
      (if done
          (buffer-substring-no-properties (1+ start) (1- (point)))
        (goto-char start)
        nil))))

(defun latex-index-pulldown--skip-blanks ()
  "Move point over spaces, tabs and at most one newline."
  (skip-chars-forward " \t")
  (when (eq (char-after) ?\n)
    (forward-char 1)
    (skip-chars-forward " \t")))

(defconst latex-index-pulldown--greek-letters
  '("alpha" "beta" "gamma" "delta" "epsilon" "zeta" "eta" "theta"
    "iota" "kappa" "lambda" "mu" "nu" "xi" "pi" "rho" "sigma" "tau"
    "upsilon" "phi" "chi" "psi" "omega" "Gamma" "Delta" "Theta"
    "Lambda" "Xi" "Pi" "Sigma" "Upsilon" "Phi" "Psi" "Omega")
  "Greek letter commands whose names are kept in menu titles.")

(defun latex-index-pulldown--clean-title (text)
  "Return TEXT with LaTeX markup reduced to plain words for a menu."
  (when text
    (let ((s text))
      ;; Drop comments.
      (setq s (replace-regexp-in-string "\\(^\\|[^\\]\\)%.*$" "\\1" s))
      ;; Commands whose argument should vanish entirely.
      (setq s (replace-regexp-in-string
               "\\\\\\(label\\|index\\|footnote\\|cite[a-zA-Z]*\\|ref\\|eqref\\|protect\\)\\*?\\(\\[[^]]*\\]\\)?\\({[^{}]*}\\)?"
               "" s))
      ;; Line breaks and ties.
      (setq s (replace-regexp-in-string "\\\\\\\\\\(\\[[^]]*\\]\\)?" " " s))
      (setq s (replace-regexp-in-string "~" " " s))
      ;; Escaped special characters keep the character.
      (setq s (replace-regexp-in-string "\\\\\\([&%$#_{}]\\)" "\\1" s))
      ;; Greek letters keep their names, so $\alpha$ reads as alpha.
      (setq s (replace-regexp-in-string
               (concat "\\\\\\("
                       (regexp-opt latex-index-pulldown--greek-letters)
                       "\\)\\([^a-zA-Z]\\|\\'\\)")
               "\\1\\2" s))
      ;; Remaining commands, such as \emph or \textbf, lose the name only.
      (setq s (replace-regexp-in-string "\\\\[a-zA-Z@]+\\*?" "" s))
      ;; Braces and inline math delimiters.
      (setq s (replace-regexp-in-string "[{}$]" "" s))
      (setq s (replace-regexp-in-string "[ \t\n]+" " " s))
      (string-trim s))))

;;;; Locating included files

(defun latex-index-pulldown--master-file ()
  "Return the absolute name of the master file of the current buffer.
Use AUCTeX's `TeX-master-file' when it is available, otherwise the
file visited by the current buffer.  Return nil when there is neither."
  (let ((master (and (fboundp 'TeX-master-file)
                     (ignore-errors (TeX-master-file t)))))
    (cond
     ((and master (file-exists-p (expand-file-name master)))
      (expand-file-name master))
     (buffer-file-name (expand-file-name buffer-file-name)))))

(defun latex-index-pulldown--search-dirs (dirs)
  "Return DIRS followed by their parent directories.
Parents are added up to `latex-index-pulldown-search-parent-levels'
levels, nearest first, without duplicates."
  (let ((result (copy-sequence (delq nil dirs))))
    (dolist (dir (delq nil dirs))
      (let ((d (file-name-as-directory (expand-file-name dir))))
        (dotimes (_ latex-index-pulldown-search-parent-levels)
          (let ((parent (file-name-directory (directory-file-name d))))
            (unless (or (null parent) (equal parent d))
              (setq d parent)
              (setq result (append result (list d))))))))
    (delete-dups (mapcar (lambda (d) (file-name-as-directory
                                      (expand-file-name d)))
                         result))))

(defun latex-index-pulldown--resolve-file (name dirs)
  "Return the absolute file name for the LaTeX argument NAME.
Try each directory in DIRS in order, with NAME as given and with
\".tex\" appended.  Return nil when no file exists."
  (let ((name (string-trim name)))
    (cl-loop for dir in (delete-dups (delq nil dirs))
             for base = (expand-file-name name dir)
             for hit = (cond ((and (file-regular-p base)
                                   (string-match-p "\\.[a-zA-Z]+\\'" name))
                              base)
                             ((file-regular-p (concat base ".tex"))
                              (concat base ".tex"))
                             ((file-regular-p base) base))
             when hit return hit)))

(defmacro latex-index-pulldown--with-file-text (file &rest body)
  "Run BODY in a temporary buffer holding the text of FILE.
When a live buffer visits FILE, copy its text so that unsaved edits
are seen."
  (declare (indent 1))
  `(let ((live (find-buffer-visiting ,file)))
     (with-temp-buffer
       (if live
           (insert-buffer-substring-no-properties live)
         (insert-file-contents ,file))
       (goto-char (point-min))
       ,@body)))

;;;; The scanner

(cl-defstruct (latex-index-pulldown--scan
               (:constructor latex-index-pulldown--make-scan)
               (:copier nil))
  "State shared by one scan of a document and its included files."
  (entries nil :documentation "Entries found so far, newest first.")
  (level 0 :documentation "Level of the most recent heading.")
  (visited (make-hash-table :test #'equal)
           :documentation "Files already scanned, as hash keys."))

(defun latex-index-pulldown--build-regexp ()
  "Return the regexp for every command the scanner handles.
The numbered groups tell `latex-index-pulldown--scan-file' which
kind of command matched."
  (concat
   "\\\\\\(?:"
   ;; 1: sectioning command name, 2: optional star
   "\\(" (regexp-opt (mapcar #'car latex-index-pulldown-section-levels))
   "\\)\\(\\*?\\)[ \t]*[[{]"
   "\\|"
   ;; 3: environment name in \begin{...}
   "begin[ \t]*{\\("
   (regexp-opt (append latex-index-pulldown-figure-environments
                       latex-index-pulldown-table-environments))
   "\\)}"
   "\\|"
   ;; 4: include command name
   "\\(" (regexp-opt latex-index-pulldown-include-commands) "\\)"
   "\\(?:[ \t]*{\\|[ \t]+\\)"
   "\\|"
   ;; 5: end of the document
   "\\(end[ \t]*{document}\\)"
   "\\|"
   ;; 6: environment whose body is not LaTeX, such as a code listing
   "begin[ \t]*{\\("
   (regexp-opt latex-index-pulldown-verbatim-environments)
   "\\)}"
   "\\)"))

(defun latex-index-pulldown--scan-heading (name starred file start level)
  "Parse the heading with command NAME at position START in FILE.
STARRED and LEVEL describe the command.  Point is just past the
command name and its star.  Return an entry plist."
  (skip-chars-forward " \t")
  (let ((short (latex-index-pulldown--read-group ?\[ ?\])))
    (latex-index-pulldown--skip-blanks)
    (let* ((long (latex-index-pulldown--read-group ?{ ?}))
           (label (save-excursion
                    (latex-index-pulldown--skip-blanks)
                    (when (looking-at latex-index-pulldown--label-regexp)
                      (match-string-no-properties 1)))))
      (latex-index-pulldown--make-entry
       :type 'section
       :level level
       :command name
       :starred starred
       :title (latex-index-pulldown--clean-title (or long short ""))
       :label label
       :file file
       :pos start
       :line (line-number-at-pos start)))))

(defun latex-index-pulldown--scan-float (env file start level)
  "Parse the float environment ENV that begins at START in FILE.
LEVEL is the nesting level to record.  Point is after \\begin{ENV}.
Return an entry plist, and leave point after the caption, or after
the environment when it has no caption."
  (let ((limit (save-excursion
                 (if (re-search-forward
                      (latex-index-pulldown--end-regexp env) nil t)
                     (match-beginning 0)
                   (point-max))))
        caption label)
    (save-excursion
      (while (and (not caption)
                  (re-search-forward "\\\\caption\\*?[ \t]*" limit t))
        (unless (latex-index-pulldown--in-comment-p (match-beginning 0))
          (let ((short (latex-index-pulldown--read-group ?\[ ?\])))
            (latex-index-pulldown--skip-blanks)
            (setq caption (or (latex-index-pulldown--read-group ?{ ?})
                              short
                              ""))))))
    (save-excursion
      (while (and (not label)
                  (re-search-forward latex-index-pulldown--label-regexp
                                     limit t))
        (unless (latex-index-pulldown--in-comment-p (match-beginning 0))
          (setq label (match-string-no-properties 1)))))
    (goto-char limit)
    (latex-index-pulldown--make-entry
     :type (if (member env latex-index-pulldown-table-environments)
               'table
             'figure)
     :level level
     :command env
     :title (latex-index-pulldown--clean-title (or caption ""))
     :label label
     :file file
     :pos start
     :line (line-number-at-pos start))))

(defun latex-index-pulldown--read-include-argument ()
  "Read the file argument of an include command at point.
Accept both \\input{name} and the TeX form \\input name.  Return the
argument and leave point after it, or return nil."
  (skip-chars-forward " \t")
  (if (eq (char-after) ?{)
      (latex-index-pulldown--read-group ?{ ?})
    (when (looking-at "[^ \t\n%{}]+")
      (goto-char (match-end 0))
      (match-string-no-properties 0))))

(defun latex-index-pulldown--scan-include (command arg file root-dir scan depth)
  "Scan the file named by ARG, included from FILE with COMMAND.
ROOT-DIR, SCAN and DEPTH are as in `latex-index-pulldown--scan-file'.
Add a `file' entry as `latex-index-pulldown-show-files' asks.  Return
non-nil when the included file reached \\end{document}."
  (when (and latex-index-pulldown-follow-includes
             (< depth latex-index-pulldown-max-depth))
    (let ((child (latex-index-pulldown--resolve-file
                  arg (latex-index-pulldown--search-dirs
                       (list root-dir (file-name-directory file))))))
      (when (and child
                 (not (gethash child (latex-index-pulldown--scan-visited scan))))
        (let ((file-entry (latex-index-pulldown--make-entry
                           :type 'file
                           :level (1+ (latex-index-pulldown--scan-level scan))
                           :command command
                           :title (file-name-nondirectory child)
                           :file child))
              (before (latex-index-pulldown--scan-entries scan))
              stop)
          (when (eq latex-index-pulldown-show-files 'all)
            (push file-entry (latex-index-pulldown--scan-entries scan)))
          (setq stop (latex-index-pulldown--scan-file
                      child root-dir scan (1+ depth)))
          ;; A file that added nothing, such as an empty template,
          ;; still gets an item that opens it.
          (when (and (eq latex-index-pulldown-show-files 'empty)
                     (eq (latex-index-pulldown--scan-entries scan) before))
            (push file-entry (latex-index-pulldown--scan-entries scan)))
          stop)))))

(defun latex-index-pulldown--scan-file (file root-dir scan depth)
  "Scan FILE for entries and push them onto the entries of SCAN.
ROOT-DIR is the directory of the master file, against which included
file names are resolved.  SCAN is a `latex-index-pulldown--scan'
record shared by the whole document.  DEPTH counts the include
nesting.  Return non-nil when \\end{document} was reached, so that the
caller stops scanning."
  (let ((regexp (latex-index-pulldown--build-regexp))
        (stop nil))
    (puthash file t (latex-index-pulldown--scan-visited scan))
    (latex-index-pulldown--with-file-text file
      (let ((case-fold-search nil))
        (while (and (not stop) (re-search-forward regexp nil t))
          (let ((start (match-beginning 0)))
            (unless (latex-index-pulldown--in-comment-p start)
              (cond
               ;; Sectioning command.
               ((match-beginning 1)
                (let* ((name (match-string-no-properties 1))
                       (starred (string= (match-string-no-properties 2) "*"))
                       (level (cdr (assoc name
                                          latex-index-pulldown-section-levels))))
                  (goto-char (match-end 2))
                  (push (latex-index-pulldown--scan-heading
                         name starred file start level)
                        (latex-index-pulldown--scan-entries scan))
                  (setf (latex-index-pulldown--scan-level scan) level)))
               ;; Figure or table environment.
               ((match-beginning 3)
                (let ((env (match-string-no-properties 3)))
                  (goto-char (match-end 0))
                  (push (latex-index-pulldown--scan-float
                         env file start
                         (1+ (latex-index-pulldown--scan-level scan)))
                        (latex-index-pulldown--scan-entries scan))))
               ;; \input, \include or \subfile.
               ((match-beginning 4)
                (let ((command (match-string-no-properties 4)))
                  ;; Back up so that an opening brace is read as the
                  ;; start of the argument.
                  (goto-char (1- (match-end 0)))
                  (let ((arg (latex-index-pulldown--read-include-argument)))
                    (when arg
                      (setq stop (latex-index-pulldown--scan-include
                                  command arg file root-dir scan depth))))))
               ;; \end{document}.  Only the master file ends the
               ;; document.  A chapter file may mention \end{document},
               ;; for example in a listing, and must not hide the files
               ;; after it.
               ((match-beginning 5)
                (when (= depth 0)
                  (setq stop t)))
               ;; Skip the body of verbatim and listing environments.
               ((match-beginning 6)
                (unless (re-search-forward
                         (latex-index-pulldown--end-regexp
                          (match-string-no-properties 6))
                         nil t)
                  (goto-char (point-max))))))))))
    stop))

;;;; Collecting and caching the outline

(defvar latex-index-pulldown--cache (make-hash-table :test #'equal)
  "Parsed documents keyed by master file.
Each value is a list (SETTINGS STAMPS ENTRIES).  SETTINGS records the
options that affect parsing, and STAMPS pairs each scanned file with
its modification stamp.")

(defvar latex-index-pulldown--parent-cache (make-hash-table :test #'equal)
  "Parent lookups keyed by file name.
Each value is a cons of the lookup time and the result.")

(defconst latex-index-pulldown--parent-cache-seconds 30
  "How long a parent lookup is reused before folders are searched again.")

(defun latex-index-pulldown--settings ()
  "Return the option values that affect the scanner results."
  (list latex-index-pulldown-section-levels
        latex-index-pulldown-verbatim-environments
        latex-index-pulldown-figure-environments
        latex-index-pulldown-table-environments
        latex-index-pulldown-include-commands
        latex-index-pulldown-follow-includes
        latex-index-pulldown-show-files
        latex-index-pulldown-search-parent-levels
        latex-index-pulldown-max-depth))

(defun latex-index-pulldown--stamp (file)
  "Return a modification stamp for the text of FILE."
  (let ((buf (find-buffer-visiting file)))
    (if buf
        (list buf (buffer-chars-modified-tick buf))
      (file-attribute-modification-time (file-attributes file)))))

(defun latex-index-pulldown--cache-valid-p (cached)
  "Return non-nil when the CACHED value still matches the files."
  (and cached
       (equal (nth 0 cached) (latex-index-pulldown--settings))
       (cl-every (lambda (pair)
                   (equal (cdr pair)
                          (latex-index-pulldown--stamp (car pair))))
                 (nth 1 cached))))

(defun latex-index-pulldown-clear-cache ()
  "Forget every parsed document, so that the next menu rereads files."
  (interactive)
  (clrhash latex-index-pulldown--cache)
  (clrhash latex-index-pulldown--parent-cache))

;;;###autoload
(defun latex-index-pulldown-collect (&optional file)
  "Return the table-of-contents entries of the LaTeX document.
Start from FILE, or from the master file of the current buffer when
FILE is nil, and follow included files.  The result is a flat list
of entry plists in document order; see the Commentary for the keys.
The result is cached until one of the scanned files changes, so do
not modify it."
  (let ((root (or (and file (expand-file-name file))
                  (latex-index-pulldown--master-file))))
    (unless root
      (user-error "This buffer is not visiting a file"))
    (let ((cached (gethash root latex-index-pulldown--cache)))
      (if (latex-index-pulldown--cache-valid-p cached)
          (nth 2 cached)
        (let ((scan (latex-index-pulldown--make-scan))
              stamps entries)
          (latex-index-pulldown--scan-file
           root (file-name-directory root) scan 0)
          (setq entries (nreverse (latex-index-pulldown--scan-entries scan)))
          (maphash (lambda (f _)
                     (push (cons f (latex-index-pulldown--stamp f)) stamps))
                   (latex-index-pulldown--scan-visited scan))
          (puthash root (list (latex-index-pulldown--settings) stamps entries)
                   latex-index-pulldown--cache)
          entries)))))

(defun latex-index-pulldown-tree (entries)
  "Nest the flat list ENTRIES by their :level values.
Return a list of nodes.  Each node is a cons whose car is an entry
and whose cdr is the list of child nodes.  A heading collects every
later entry with a deeper level until an entry of the same or a
shallower level appears."
  (let* ((root (list (list :level -1)))
         (stack (list root)))
    (dolist (entry entries)
      (let ((node (list entry)))
        (while (>= (plist-get (car (car stack)) :level)
                   (plist-get entry :level))
          (pop stack))
        (setcdr (car stack) (append (cdr (car stack)) (list node)))
        (when (eq (plist-get entry :type) 'section)
          (push node stack))))
    (cdr root)))

;;;; Parent files

(defun latex-index-pulldown--includes-of (file)
  "Return the files that FILE includes, as (CHILD . LINE) pairs.
CHILD is an absolute file name and LINE is the line of the command."
  (let ((re (concat "\\\\" (regexp-opt latex-index-pulldown-include-commands t)
                    "\\(?:[ \t]*{\\([^}\n]+\\)}\\|[ \t]+\\([^ \t\n%{}]+\\)\\)"))
        (dirs (latex-index-pulldown--search-dirs
               (list (file-name-directory file))))
        result)
    (latex-index-pulldown--with-file-text file
      (let ((case-fold-search nil))
        (while (re-search-forward re nil t)
          (unless (latex-index-pulldown--in-comment-p (match-beginning 0))
            (let ((child (latex-index-pulldown--resolve-file
                          (or (match-string-no-properties 2)
                              (match-string-no-properties 3))
                          dirs)))
              (when child
                (push (cons child (line-number-at-pos (match-beginning 0)))
                      result)))))))
    (nreverse result)))

(defun latex-index-pulldown--search-parent (file)
  "Search the folders around FILE for the file that includes it.
Return a cons (PARENT . LINE), or nil when no parent is found.
Folders are searched nearest first, starting with the folder of FILE."
  (let ((stem (file-name-sans-extension (file-name-nondirectory file)))
        (found nil))
    (cl-loop
     for dir in (latex-index-pulldown--search-dirs
                 (list (file-name-directory file)))
     until found
     do (dolist (candidate (ignore-errors
                             (directory-files dir t "\\.tex\\'" t)))
          (when (and (not found)
                     (file-regular-p candidate)
                     (not (equal candidate file))
                     ;; Cheap test before parsing: the name must appear.
                     (with-temp-buffer
                       (insert-file-contents candidate)
                       (search-forward stem nil t)))
            (let ((hit (assoc file (latex-index-pulldown--includes-of
                                    candidate))))
              (when hit
                (setq found (cons candidate (cdr hit))))))))
    found))

(defun latex-index-pulldown-find-parent (file)
  "Return (PARENT . LINE) for the file that includes FILE, or nil.
LINE is the line of the include command in PARENT.  Results are
cached for `latex-index-pulldown--parent-cache-seconds' seconds."
  (let* ((file (expand-file-name file))
         (cached (gethash file latex-index-pulldown--parent-cache)))
    (if (and cached
             (< (float-time (time-since (car cached)))
                latex-index-pulldown--parent-cache-seconds))
        (cdr cached)
      (let ((result (latex-index-pulldown--search-parent file)))
        (puthash file (cons (current-time) result)
                 latex-index-pulldown--parent-cache)
        result))))

(defun latex-index-pulldown--ancestors (file)
  "Return the chain of (PARENT . LINE) pairs above FILE, nearest first."
  (let ((seen (list (expand-file-name file)))
        (current file)
        chain)
    (while (let ((up (latex-index-pulldown-find-parent current)))
             (when (and up (not (member (car up) seen)))
               (push (car up) seen)
               (push up chain)
               (setq current (car up)))))
    (nreverse chain)))

(defun latex-index-pulldown--parent-entries (file)
  "Return the Parent and Master entries for FILE.
The Parent entry points at the include line in the nearest parent.
The Master entry points at the include line in the top file, and is
left out when the top file is the parent."
  (let ((chain (latex-index-pulldown--ancestors file)))
    (cl-flet ((make (type pair)
                (latex-index-pulldown--make-entry
                 :type type :level 0 :command "include"
                 :title (file-name-nondirectory (car pair))
                 :file (car pair) :line (cdr pair))))
      (cond
       ((null chain) nil)
       ((null (cdr chain)) (list (make 'parent (car chain))))
       (t (list (make 'parent (car chain))
                (make 'master (car (last chain)))))))))

;;;; Jumping to an entry

(defun latex-index-pulldown--entry-regexp (entry)
  "Return a regexp that matches the start of ENTRY in the source."
  (let ((cmd (regexp-quote (plist-get entry :command))))
    (if (eq (plist-get entry :type) 'section)
        (concat "\\\\" cmd "\\*?[ \t]*[[{]")
      (concat "\\\\begin[ \t]*{" cmd "}"))))

(defun latex-index-pulldown--skip-to-body ()
  "Move point past leading comment and blank lines of the buffer.
When the file holds nothing else, leave point at its end, ready for
typing."
  (while (and (not (eobp)) (looking-at "[ \t]*\\(%.*\\)?$"))
    (forward-line 1)))

(defconst latex-index-pulldown--relocate-window 200
  "How many lines around the recorded line to search for a moved entry.")

(defun latex-index-pulldown--relocate (entry)
  "Move point to the command of ENTRY near the current line.
The text may have moved since the menu was built.  When the recorded
line no longer starts the command, use the nearest occurrence of the
command within `latex-index-pulldown--relocate-window' lines."
  (let ((re (latex-index-pulldown--entry-regexp entry)))
    (unless (save-excursion (skip-chars-forward " \t") (looking-at re))
      (let* ((here (point))
             (window latex-index-pulldown--relocate-window)
             (lo (save-excursion (forward-line (- window)) (point)))
             (hi (save-excursion (forward-line window) (point)))
             (before (save-excursion
                       (and (re-search-backward re lo t) (point))))
             (after (save-excursion
                      (and (re-search-forward re hi t) (match-beginning 0)))))
        (cond
         ((and before after)
          (goto-char (if (< (- here before) (- after here)) before after)))
         ((or before after) (goto-char (or before after)))))))
  (skip-chars-forward " \t"))

(defun latex-index-pulldown-jump (entry)
  "Visit the file of ENTRY and move point to its command.
Push the old position onto the mark ring, so that \\[pop-to-mark-command]
or \\[pop-global-mark] returns to it."
  (let ((file (plist-get entry :file)))
    (unless (file-exists-p file)
      (user-error "File %s no longer exists" file))
    (push-mark nil t)
    (let ((buf (find-file-noselect file)))
      (unless (eq buf (current-buffer))
        (switch-to-buffer buf)))
    (widen)
    (goto-char (point-min))
    (forward-line (1- (plist-get entry :line)))
    (pcase (plist-get entry :type)
      ('file (latex-index-pulldown--skip-to-body))
      ((or 'parent 'master) (skip-chars-forward " \t"))
      (_ (latex-index-pulldown--relocate entry)))
    ;; Open any folded text around the target.
    (when (fboundp 'reveal-post-command)
      (ignore-errors (reveal-post-command)))
    (when (and (bound-and-true-p outline-minor-mode)
               (fboundp 'outline-show-entry))
      (save-excursion (ignore-errors (outline-show-entry))))
    (recenter (min 3 (/ (window-body-height) 4)))
    (run-hooks 'latex-index-pulldown-after-jump-hook)))

;;;; The menu

(defun latex-index-pulldown--floats-inline-p ()
  "Return non-nil when figures and tables go under their headings."
  (memq latex-index-pulldown-float-placement '(inline both)))

(defun latex-index-pulldown--floats-separate-p ()
  "Return non-nil when figures and tables get lists of their own."
  (memq latex-index-pulldown-float-placement '(separate both)))

(defun latex-index-pulldown--label (entry &optional with-prefix)
  "Return the menu label for ENTRY.
When WITH-PREFIX is non-nil, figures and tables get the prefix from
`latex-index-pulldown-float-prefixes'."
  (let* ((title (plist-get entry :title))
         (title (if (string-empty-p title) "(untitled)" title))
         (prefix (and with-prefix
                      (cdr (assq (plist-get entry :type)
                                 latex-index-pulldown-float-prefixes))))
         (text (concat (or prefix "") title)))
    ;; A label that starts with -- would turn into a separator.
    (when (string-prefix-p "--" text)
      (setq text (concat " " text)))
    (truncate-string-to-width text latex-index-pulldown-title-width
                              nil nil "...")))

(defun latex-index-pulldown--help (entry)
  "Return the tooltip text for ENTRY."
  (if (eq (plist-get entry :type) 'file)
      (concat "Open " (abbreviate-file-name (plist-get entry :file)))
    (concat (format "%s:%d" (file-name-nondirectory (plist-get entry :file))
                    (plist-get entry :line))
            (if (plist-get entry :label)
                (format "  (%s)" (plist-get entry :label))
              ""))))

(defun latex-index-pulldown--command (entry)
  "Return an interactive command that jumps to ENTRY."
  (lambda ()
    (interactive)
    (latex-index-pulldown-jump entry)))

;; Every menu item needs its own event symbol.  COUNTER, a one-element
;; list, is shared by one whole menu so that the symbols never repeat.

(defun latex-index-pulldown--next-event (counter &optional kind)
  "Return a fresh event vector for a menu item, advancing COUNTER.
KIND, such as \"sep\", goes into the event name."
  (vector (intern (format "latex-index-pulldown-%s%d"
                          (if kind (concat kind "-") "")
                          (cl-incf (car counter))))))

(defun latex-index-pulldown--add-item (map counter entry &optional with-prefix)
  "Append a menu item for ENTRY to the keymap MAP.
COUNTER makes event names unique.  WITH-PREFIX is passed to
`latex-index-pulldown--label'."
  (define-key-after map (latex-index-pulldown--next-event counter)
    (list 'menu-item (latex-index-pulldown--label entry with-prefix)
          (latex-index-pulldown--command entry)
          :help (latex-index-pulldown--help entry))))

(defun latex-index-pulldown--add-separator (map counter)
  "Append a separator line to the keymap MAP, using COUNTER."
  (define-key-after map (latex-index-pulldown--next-event counter "sep")
    '(menu-item "--")))

(defun latex-index-pulldown--fill (map nodes counter)
  "Append menu items for the tree NODES to the keymap MAP.
COUNTER makes event names unique."
  (let ((inline (latex-index-pulldown--floats-inline-p)))
    (dolist (node nodes)
      (let ((entry (car node))
            (children (if inline
                          (cdr node)
                        (cl-remove-if (lambda (child)
                                        (latex-index-pulldown--float-p
                                         (car child)))
                                      (cdr node)))))
        (cond
         ((and (not inline) (latex-index-pulldown--float-p entry))
          ;; Floats are listed elsewhere or not at all.
          nil)
         ((null children)
          (latex-index-pulldown--add-item map counter entry t))
         (t
          ;; A heading with children becomes a submenu.  Its first item
          ;; jumps to the heading itself.
          (let ((sub (make-sparse-keymap (plist-get entry :title))))
            (latex-index-pulldown--add-item sub counter entry)
            (latex-index-pulldown--add-separator sub counter)
            (latex-index-pulldown--fill sub children counter)
            (define-key-after map (latex-index-pulldown--next-event counter)
              (list 'menu-item (latex-index-pulldown--label entry) sub
                    :help (latex-index-pulldown--help entry))))))))))

(defun latex-index-pulldown--add-float-list (map counter entries type title)
  "Append a submenu named TITLE to MAP listing ENTRIES of TYPE.
COUNTER makes event names unique.  Do nothing when there are none."
  (let ((floats (cl-remove-if-not
                 (lambda (e) (eq (plist-get e :type) type)) entries)))
    (when floats
      (let ((sub (make-sparse-keymap title))
            (n 0))
        (dolist (e floats)
          (cl-incf n)
          (latex-index-pulldown--add-item
           sub counter
           (plist-put (copy-sequence e) :title
                      (format "%d. %s" n (plist-get e :title)))))
        (define-key-after map (latex-index-pulldown--next-event counter)
          (list 'menu-item title sub))))))

(defun latex-index-pulldown-keymap (&optional entries)
  "Return the table-of-contents menu as a keymap.
ENTRIES defaults to the result of `latex-index-pulldown-collect' for
the current buffer."
  (let ((entries (or entries (latex-index-pulldown-collect)))
        (map (make-sparse-keymap latex-index-pulldown-menu-title))
        (counter (list 0))
        (parents (and latex-index-pulldown-show-parents
                      buffer-file-name
                      (latex-index-pulldown--parent-entries
                       buffer-file-name))))
    (when parents
      (dolist (p parents)
        (latex-index-pulldown--add-item map counter p t))
      (latex-index-pulldown--add-separator map counter))
    (if (null entries)
        (define-key-after map [latex-index-pulldown-empty]
          '(menu-item "No headings found" ignore :enable nil))
      (latex-index-pulldown--fill map (latex-index-pulldown-tree entries)
                                  counter)
      (when (latex-index-pulldown--floats-separate-p)
        (when (cl-some #'latex-index-pulldown--float-p entries)
          (latex-index-pulldown--add-separator map counter))
        (latex-index-pulldown--add-float-list
         map counter entries 'figure "List of Figures")
        (latex-index-pulldown--add-float-list
         map counter entries 'table "List of Tables")))
    (latex-index-pulldown--add-separator map counter)
    (define-key-after map [latex-index-pulldown-outline]
      '(menu-item "Show Outline Buffer" latex-index-pulldown-show-outline
                  :help "List the outline in a separate buffer"))
    map))

(defun latex-index-pulldown--menu-filter (_ignored)
  "Rebuild the menu each time it opens.
Return a placeholder keymap that shows the error message when the
menu cannot be built, for example in a buffer with no file."
  (condition-case err
      (latex-index-pulldown-keymap)
    (error
     (let ((map (make-sparse-keymap latex-index-pulldown-menu-title)))
       (define-key map [latex-index-pulldown-error]
         (list 'menu-item (error-message-string err) 'ignore :enable nil))
       map))))

;;;###autoload
(defun latex-index-pulldown-popup (&optional event)
  "Pop up the table-of-contents menu.
When called from a mouse EVENT, show the menu at the mouse; from the
keyboard, show it at point."
  (interactive (list last-nonmenu-event))
  (let* ((map (latex-index-pulldown--menu-filter nil))
         (position (if (mouse-event-p event)
                       event
                     (let ((xy (posn-x-y (posn-at-point))))
                       (list (list (car xy) (+ (cdr xy) (default-line-height)))
                             (selected-window)))))
         (choice (x-popup-menu position map)))
    (when choice
      (let ((cmd (lookup-key map (apply #'vector choice))))
        (when (eq (car-safe cmd) 'menu-item)
          (setq cmd (nth 2 cmd)))
        (when (commandp cmd)
          (call-interactively cmd))))))

;;;; Minor mode, menu bar and context menu

(defvar latex-index-pulldown-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map [menu-bar latex-index-pulldown]
      `(menu-item ,latex-index-pulldown-menu-title
                  ,(make-sparse-keymap latex-index-pulldown-menu-title)
                  :filter latex-index-pulldown--menu-filter))
    map)
  "Keymap for `latex-index-pulldown-mode'.
It holds the menu-bar entry.  Bind `latex-index-pulldown-popup' here
to open the menu from the keyboard.")

(defun latex-index-pulldown-context-menu (menu _click)
  "Add the table of contents as a submenu of the context MENU.
This function is meant for `context-menu-functions'."
  (when (bound-and-true-p latex-index-pulldown-mode)
    (let ((item (list 'menu-item latex-index-pulldown-context-menu-title
                      (latex-index-pulldown--menu-filter nil))))
      (if (eq latex-index-pulldown-context-menu-position 'bottom)
          (define-key-after menu [latex-index-pulldown] item)
        ;; A keymap's first element is the symbol `keymap', and a menu
        ;; title string may follow it; insert the item after both.
        (let ((tail (if (stringp (cadr menu)) (cdr menu) menu)))
          (setcdr tail (cons (cons 'latex-index-pulldown item)
                             (cons '(latex-index-pulldown-sep menu-item "--")
                                   (cdr tail))))))))
  menu)

;;;###autoload
(define-minor-mode latex-index-pulldown-mode
  "Show a table-of-contents menu for the current LaTeX document.
The menu appears in the menu bar under `latex-index-pulldown-menu-title'
and at the top of the right-click menu when `context-menu-mode' is on.
It lists the parts, chapters, sections, figures and tables of the
whole document, including files pulled in with \\input, \\include
and \\subfile.  Choose an entry to jump to it.

Turn it on for every AUCTeX buffer with
  (add-hook \\='TeX-mode-hook #\\='latex-index-pulldown-mode)
`TeX-mode-hook' also runs for files that AUCTeX opens in plain TeX
mode, such as a file that holds only \\include lines.

\\{latex-index-pulldown-mode-map}"
  :lighter " TOC"
  :keymap latex-index-pulldown-mode-map
  (if latex-index-pulldown-mode
      (progn
        (add-hook 'context-menu-functions
                  #'latex-index-pulldown-context-menu 90 t)
        (when (and latex-index-pulldown-enable-context-menu-mode
                   (fboundp 'context-menu-mode)
                   (not (bound-and-true-p context-menu-mode)))
          (context-menu-mode 1)))
    (remove-hook 'context-menu-functions
                 #'latex-index-pulldown-context-menu t)))

;;;; Outline buffer

;;;###autoload
(defun latex-index-pulldown-show-outline ()
  "Display the parsed outline of the current LaTeX document.
This command is a preview of what the pulldown menu will list.
Each line shows the indented title, the file and the line number."
  (interactive)
  (let ((entries (latex-index-pulldown-collect)))
    (with-current-buffer (get-buffer-create "*LaTeX outline*")
      (let ((inhibit-read-only t))
        (erase-buffer)
        (dolist (e entries)
          (insert (make-string (* 2 (plist-get e :level)) ?\s)
                  (pcase (plist-get e :type)
                    ('figure "Figure: ")
                    ('table "Table: ")
                    ('file "File: ")
                    (_ ""))
                  (plist-get e :title)
                  (format "  [%s:%d]\n"
                          (file-name-nondirectory (plist-get e :file))
                          (plist-get e :line))))
        (goto-char (point-min))
        (special-mode))
      (display-buffer (current-buffer)))))

(provide 'latex-index-pulldown)
;;; latex-index-pulldown.el ends here
