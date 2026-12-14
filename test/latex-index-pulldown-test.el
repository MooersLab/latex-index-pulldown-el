;;; latex-index-pulldown-test.el --- Tests for latex-index-pulldown -*- lexical-binding: t; -*-

;;; Code:

(require 'ert)
(require 'latex-index-pulldown)

(defconst latex-index-pulldown-test-dir
  (file-name-directory (or load-file-name buffer-file-name)))

(defun latex-index-pulldown-test--entries ()
  (latex-index-pulldown-collect
   (expand-file-name "fixture/main.tex" latex-index-pulldown-test-dir)))

(defun latex-index-pulldown-test--summary (entries)
  (mapcar (lambda (e)
            (list (plist-get e :type) (plist-get e :level)
                  (plist-get e :title)
                  (file-name-nondirectory (plist-get e :file))))
          entries))

(ert-deftest latex-index-pulldown-test-collect-order ()
  (should (equal (latex-index-pulldown-test--summary
                  (latex-index-pulldown-test--entries))
                 '((section 1 "Preface" "main.tex")
                   (section 0 "Foundations" "main.tex")
                   (section 1 "Crystals" "ch01.tex")
                   (section 2 "Growing crystals" "ch01.tex")
                   (figure 3 "Crystals of RNA in a nested drop" "ch01.tex")
                   (section 3 "Seeding" "ch01.tex")
                   (section 1 "Diffraction" "ch02.tex")
                   (section 2 "Data collection" "ch02.tex")
                   (figure 3 "Diffraction pattern" "ch02.tex")
                   (section 2 "A long title with % sign and cite" "main.tex")
                   (table 3 "Results of refinement" "main.tex")))))

(ert-deftest latex-index-pulldown-test-labels-and-lines ()
  (let ((entries (latex-index-pulldown-test--entries)))
    (should (equal (mapcar (lambda (e) (plist-get e :label)) entries)
                   '(nil nil "ch:crystals" nil "fig:crystals" nil
                         nil nil nil "sec:long" "tab:refine")))
    (should (plist-get (nth 0 entries) :starred))
    (should (= (plist-get (nth 3 entries) :line) 3))
    (should (= (plist-get (nth 10 entries) :line) 13))))

(ert-deftest latex-index-pulldown-test-tree ()
  (let* ((tree (latex-index-pulldown-tree (latex-index-pulldown-test--entries)))
         (titles (lambda (nodes) (mapcar (lambda (n) (plist-get (car n) :title)) nodes))))
    (should (equal (funcall titles tree) '("Preface" "Foundations")))
    (let ((part (cdr (nth 1 tree))))
      (should (equal (funcall titles part) '("Crystals" "Diffraction")))
      (should (equal (funcall titles (cdr (car part))) '("Growing crystals")))
      (should (equal (funcall titles (cdr (car (cdr (car part)))))
                     '("Crystals of RNA in a nested drop" "Seeding"))))))

(ert-deftest latex-index-pulldown-test-unsaved-buffer ()
  (let* ((file (expand-file-name "fixture/chapters/ch02.tex"
                                 latex-index-pulldown-test-dir))
         (buf (find-file-noselect file)))
    (unwind-protect
        (with-current-buffer buf
          (goto-char (point-max))
          (insert "\\section{Unsaved section}\n")
          (should (member "Unsaved section"
                          (mapcar (lambda (e) (plist-get e :title))
                                  (latex-index-pulldown-test--entries)))))
      (with-current-buffer buf (set-buffer-modified-p nil))
      (kill-buffer buf))))

(ert-deftest latex-index-pulldown-test-clean-title ()
  (should (equal (latex-index-pulldown--clean-title
                  "The $\\alpha$-helix\\\\ in \\textit{RNA}\\footnote{x}")
                 "The alpha-helix in RNA")))

;;;; Menu tests

(defun latex-index-pulldown-test--menu-labels (map)
  "Return the labels of MAP as a nested list; submenus become lists."
  (let (out)
    (map-keymap
     (lambda (_ev binding)
       (when (eq (car-safe binding) 'menu-item)
         (let ((label (nth 1 binding))
               (def (nth 2 binding)))
           (push (if (keymapp def)
                     (cons label (latex-index-pulldown-test--menu-labels def))
                   label)
                 out))))
     map)
    (nreverse out)))

(ert-deftest latex-index-pulldown-test-menu-structure ()
  (let ((latex-index-pulldown-float-placement 'both))
    (should
     (equal
      (latex-index-pulldown-test--menu-labels
       (latex-index-pulldown-keymap (latex-index-pulldown-test--entries)))
      '("Preface"
        ("Foundations" "Foundations" "--"
         ("Crystals" "Crystals" "--"
          ("Growing crystals" "Growing crystals" "--"
           "Fig: Crystals of RNA in a nested drop" "Seeding"))
         ("Diffraction" "Diffraction" "--"
          ("Data collection" "Data collection" "--"
           "Fig: Diffraction pattern")
          ("A long title with % sign and cite"
           "A long title with % sign and cite" "--"
           "Tab: Results of refinement")))
        "--"
        ("List of Figures" "1. Crystals of RNA in a nested drop"
         "2. Diffraction pattern")
        ("List of Tables" "1. Results of refinement")
        "--" "Show Outline Buffer")))))

(ert-deftest latex-index-pulldown-test-menu-separate-floats ()
  (let ((latex-index-pulldown-float-placement 'separate))
    (let ((labels (latex-index-pulldown-test--menu-labels
                   (latex-index-pulldown-keymap
                    (latex-index-pulldown-test--entries)))))
      ;; "Growing crystals" now holds only "Seeding".
      (should (equal (nth 3 (nth 3 (nth 1 labels)))
                     '("Growing crystals" "Growing crystals" "--" "Seeding")))
      (should (assoc "List of Figures" (seq-filter #'consp labels))))))

(ert-deftest latex-index-pulldown-test-menu-unique-events ()
  ;; Two headings with the same title must both survive.
  (let* ((e1 (list :type 'section :level 1 :title "Methods" :file "/a.tex"
                   :pos 1 :line 1 :command "chapter"))
         (e2 (plist-put (copy-sequence e1) :line 9))
         (labels (latex-index-pulldown-test--menu-labels
                  (latex-index-pulldown-keymap (list e1 e2)))))
    (should (equal (seq-take labels 2) '("Methods" "Methods")))))

(ert-deftest latex-index-pulldown-test-jump ()
  (let* ((entries (latex-index-pulldown-test--entries))
         (fig (seq-find (lambda (e) (equal (plist-get e :label) "fig:crystals"))
                        entries)))
    (unwind-protect
        (save-window-excursion
          (latex-index-pulldown-jump fig)
          (should (equal (buffer-file-name) (plist-get fig :file)))
          (should (looking-at "\\\\begin{figure}"))
          (should (= (line-number-at-pos) 4)))
      (let ((b (find-buffer-visiting (plist-get fig :file))))
        (when b (kill-buffer b))))))

(ert-deftest latex-index-pulldown-test-jump-after-edit ()
  ;; Lines inserted after the menu was built shift the target.
  (let* ((entries (latex-index-pulldown-test--entries))
         (sec (seq-find (lambda (e) (equal (plist-get e :title) "Data collection"))
                        entries))
         (buf (find-file-noselect (plist-get sec :file))))
    (unwind-protect
        (save-window-excursion
          (with-current-buffer buf
            (goto-char (point-min))
            (insert "\n\n"))
          (latex-index-pulldown-jump sec)
          (should (looking-at "\\\\section{Data collection}")))
      (with-current-buffer buf (set-buffer-modified-p nil))
      (kill-buffer buf))))

;;;; Minor mode tests

(defmacro latex-index-pulldown-test--in-main (&rest body)
  "Run BODY in a buffer visiting the fixture's main.tex."
  `(let ((buf (find-file-noselect
               (expand-file-name "fixture/main.tex" latex-index-pulldown-test-dir))))
     (unwind-protect
         (with-current-buffer buf ,@body)
       (kill-buffer buf))))

(ert-deftest latex-index-pulldown-test-mode-menu-bar ()
  (latex-index-pulldown-test--in-main
   (latex-index-pulldown-mode 1)
   (should (memq #'latex-index-pulldown-context-menu context-menu-functions))
   (let* ((binding (cdr (assq 'latex-index-pulldown
                              (lookup-key latex-index-pulldown-mode-map
                                          [menu-bar]))))
          (filter (plist-get (nthcdr 3 binding) :filter))
          (map (funcall filter (nth 2 binding))))
     (should (equal (nth 1 binding) "TOC"))
     (should (equal (car (latex-index-pulldown-test--menu-labels map))
                    "Preface")))
   (latex-index-pulldown-mode -1)
   (should-not (memq #'latex-index-pulldown-context-menu
                     context-menu-functions))))

(ert-deftest latex-index-pulldown-test-context-menu ()
  (latex-index-pulldown-test--in-main
   (latex-index-pulldown-mode 1)
   (let ((menu (make-sparse-keymap "Context Menu")))
     (define-key menu [undo] '(menu-item "Undo" undo))
     (latex-index-pulldown-context-menu menu nil)
     (let ((labels (latex-index-pulldown-test--menu-labels menu)))
       (should (equal (car (car labels)) "Table of Contents"))
       (should (equal (nth 1 labels) "--"))
       (should (equal (nth 2 labels) "Undo"))))
   (let ((latex-index-pulldown-context-menu-position 'bottom)
         (menu (make-sparse-keymap "Context Menu")))
     (define-key menu [undo] '(menu-item "Undo" undo))
     (latex-index-pulldown-context-menu menu nil)
     (should (equal (car (car (last (latex-index-pulldown-test--menu-labels menu))))
                    "Table of Contents")))
   (latex-index-pulldown-mode -1)))

(ert-deftest latex-index-pulldown-test-cache ()
  (latex-index-pulldown-clear-cache)
  (let ((a (latex-index-pulldown-test--entries))
        (b (latex-index-pulldown-test--entries)))
    (should (eq a b))
    (let ((latex-index-pulldown-float-placement 'both)
          (latex-index-pulldown-figure-environments '("figure")))
      (should-not (eq b (latex-index-pulldown-test--entries))))))

(ert-deftest latex-index-pulldown-test-auctex-master ()
  ;; With AUCTeX, a chapter buffer reports the main file as its master.
  (let* ((main (expand-file-name "fixture/main.tex" latex-index-pulldown-test-dir))
         (buf (find-file-noselect
               (expand-file-name "fixture/chapters/ch02.tex"
                                 latex-index-pulldown-test-dir))))
    (unwind-protect
        (with-current-buffer buf
          (cl-letf (((symbol-function 'TeX-master-file)
                     (lambda (&optional _ext &rest _) main)))
            (should (equal (plist-get (car (latex-index-pulldown-collect)) :title)
                           "Preface"))))
      (kill-buffer buf)
      (fmakunbound 'TeX-master-file))))

(ert-deftest latex-index-pulldown-test-include-from-parent-dir ()
  ;; A month file whose \include paths are relative to the diary root.
  (let ((latex-index-pulldown-search-parent-levels 4))
    (should (equal (mapcar (lambda (e) (plist-get e :title))
                           (latex-index-pulldown-collect
                            (expand-file-name
                             "fixture/diary/Content/12December/December.tex"
                             latex-index-pulldown-test-dir)))
                   '("Sunday 13 December" "Refinement of 0104"
                     "Monday 14 December"))))
  (let ((latex-index-pulldown-search-parent-levels 0))
    (latex-index-pulldown-clear-cache)
    (should-not (latex-index-pulldown-collect
                 (expand-file-name
                  "fixture/diary/Content/12December/December.tex"
                  latex-index-pulldown-test-dir)))))

(ert-deftest latex-index-pulldown-test-end-document-in-child ()
  ;; \end{document} in an included file, or code in a listing, must not
  ;; cut off the months that follow.
  (latex-index-pulldown-clear-cache)
  (should (equal (mapcar (lambda (e) (plist-get e :title))
                         (latex-index-pulldown-collect
                          (expand-file-name "fixture/diary/0AAAcontents.tex"
                                            latex-index-pulldown-test-dir)))
                 '("May 2026" "May 30" "May 31" "June 2026" "June 1"
                   "December 2026" "December 14" "Morning" "December 15"
                   "15December2026.tex"))))

(ert-deftest latex-index-pulldown-test-empty-template-file ()
  ;; An included file with no headings still gets an item that opens it.
  (latex-index-pulldown-clear-cache)
  (let* ((month (expand-file-name
                 "fixture/diary/Content/December/December2026.tex"
                 latex-index-pulldown-test-dir))
         (latex-index-pulldown-show-files 'empty)
         (entries (latex-index-pulldown-collect month)))
    (should (equal (mapcar (lambda (e) (list (plist-get e :type)
                                             (plist-get e :level)
                                             (plist-get e :title)))
                           entries)
                   '((section 1 "December 2026")
                     (section 2 "December 14")
                     (section 3 "Morning")
                     (section 2 "December 15")
                     (file 3 "15December2026.tex"))))
    ;; The menu shows it under its heading with a File: prefix.
    (should (equal (car (last (latex-index-pulldown-test--menu-labels
                               (latex-index-pulldown-keymap entries))
                              3))
                   '("December 2026" "December 2026" "--"
                     ("December 14" "December 14" "--" "Morning")
                     ("December 15" "December 15" "--"
                      "File: 15December2026.tex"))))
    ;; Choosing it opens the file past the leading comment.
    (let ((file-entry (car (last entries))))
      (unwind-protect
          (save-window-excursion
            (latex-index-pulldown-jump file-entry)
            (should (equal (buffer-file-name) (plist-get file-entry :file)))
            (should (looking-at "Wrote 750 words")))
        (kill-buffer (find-buffer-visiting (plist-get file-entry :file))))))
  ;; With `all', every included file gets an item; with nil, none does.
  (let ((month (expand-file-name
                "fixture/diary/Content/December/December2026.tex"
                latex-index-pulldown-test-dir)))
    (let ((latex-index-pulldown-show-files 'all))
      (should (= 2 (cl-count 'file (latex-index-pulldown-collect month)
                             :key (lambda (e) (plist-get e :type))))))
    (let ((latex-index-pulldown-show-files nil))
      (should (= 0 (cl-count 'file (latex-index-pulldown-collect month)
                             :key (lambda (e) (plist-get e :type))))))))

(ert-deftest latex-index-pulldown-test-parent-navigation ()
  ;; From a daily file, the menu offers its month file and the master.
  (latex-index-pulldown-clear-cache)
  (let* ((root (expand-file-name "fixture/diary/" latex-index-pulldown-test-dir))
         (day (expand-file-name "Content/December/15December2026.tex" root))
         (month (expand-file-name "Content/December/December2026.tex" root))
         (master (expand-file-name "0AAAcontents.tex" root)))
    (should (equal (latex-index-pulldown-find-parent day) (cons month 5)))
    (should (equal (latex-index-pulldown-find-parent month) (cons master 5)))
    (should-not (latex-index-pulldown-find-parent master))
    (let ((buf (find-file-noselect day)))
      (unwind-protect
          (with-current-buffer buf
            (let ((labels (latex-index-pulldown-test--menu-labels
                           (latex-index-pulldown-keymap))))
              (should (equal (seq-take labels 3)
                             '("Parent: December2026.tex"
                               "Master: 0AAAcontents.tex" "--"))))
            (save-window-excursion
              (latex-index-pulldown-jump
               (car (latex-index-pulldown--parent-entries day)))
              (should (equal (buffer-file-name) month))
              (should (looking-at "\\\\input{./Content/December/15December2026}"))))
        (kill-buffer buf)
        (let ((m (find-buffer-visiting month))) (when m (kill-buffer m)))))
    ;; A month file has only a parent, which is also the master.
    (should (equal (mapcar (lambda (e) (plist-get e :type))
                           (latex-index-pulldown--parent-entries month))
                   '(parent)))
    ;; The option turns the items off.
    (let ((latex-index-pulldown-show-parents nil)
          (buf (find-file-noselect day)))
      (unwind-protect
          (with-current-buffer buf
            (should-not (string-prefix-p
                         "Parent"
                         (car (latex-index-pulldown-test--menu-labels
                               (latex-index-pulldown-keymap))))))
        (kill-buffer buf)))))

;;; latex-index-pulldown-test.el ends here
