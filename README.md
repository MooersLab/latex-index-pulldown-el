# latex-index-pulldown-el

[![MELPA](https://melpa.org/packages/latex-index-pulldown-badge.svg)](https://melpa.org/#/latex-index-pulldown)
[![test](https://github.com/MooersLab/latex-index-pulldown-el/actions/workflows/test.yml/badge.svg)](https://github.com/MooersLab/latex-index-pulldown-el/actions/workflows/test.yml)
[![License: GPL v3+](https://img.shields.io/badge/License-GPL%20v3%2B-blue.svg)](LICENSE)
[![Images: CC BY 4.0](https://img.shields.io/badge/Images-CC%20BY%204.0-lightgrey.svg)](images/LICENSE)
[![Emacs 28.1+](https://img.shields.io/badge/Emacs-28.1%2B-7F5AB6.svg?logo=gnu-emacs&logoColor=white)](https://www.gnu.org/software/emacs/)
[![Version](https://img.shields.io/badge/version-0.1.0-green.svg)](latex-index-pulldown.el)

A table-of-contents pulldown menu for LaTeX documents in Emacs.

`latex-index-pulldown` adds a **TOC** menu to the menu bar and a **Table of Contents** submenu to the right-click context menu of every LaTeX buffer.
The menu lists the parts, chapters, sections, figures and tables of the whole document, including every file brought in with `\input`, `\include` and `\subfile`.
Choose an entry and Emacs jumps to it.

Think of the menu as the printed table of contents of your book, with every line turned into a link back to the source.

## Table of contents

- [Features](#features)
- [Screenshots](#screenshots)
- [Requirements](#requirements)
- [Installation](#installation)
  - [package.el and MELPA](#packageel-and-melpa)
  - [use-package](#use-package)
  - [straight.el](#straightel)
  - [Manual installation](#manual-installation)
- [Quick start](#quick-start)
- [Usage](#usage)
- [Customization](#customization)
- [Info manual](#info-manual)
- [Running the tests](#running-the-tests)
- [Troubleshooting](#troubleshooting)
- [Contributing](#contributing)
- [License](#license)
- [Acknowledgments](#acknowledgments)

## Features

- **Whole-document outline.** The parser starts from the AUCTeX master file (`TeX-master`), so the full book appears even while you edit one chapter.
- **Follows included files.** `\input`, `\include` and `\subfile` are followed to any depth. Paths are looked up next to the master file, next to the including file, and in parent folders, which matches how LaTeX resolves paths against the compile folder.
- **Nested cascading menus.** Parts, chapters, sections and subsections become submenus. The first item of each submenu jumps to the heading itself.
- **Figures and tables.** Captions appear under their headings and in numbered *List of Figures* and *List of Tables* submenus.
- **Empty templates stay reachable.** An included file with no headings, such as a blank daily journal template, gets a `File:` item that opens it.
- **Move up to parent files.** When you edit a chapter or a daily entry, a `Parent:` item jumps to the `\include` or `\input` line that brings in the current file, and a `Master:` item jumps to the top file of the document.
- **Menu bar and right-click menu.** Works alongside context-menu packages such as [Anju](https://github.com/kickingvegas/anju).
- **Always current.** The menu is rebuilt each time it opens, unsaved edits are seen, and results are cached until a file changes.
- **Safe parsing.** Comments, `verbatim`, `minted`, `lstlisting` and similar environments are skipped. Only the master file's `\end{document}` ends the scan.
- **Easy return.** Every jump pushes the mark, so `C-x C-@` takes you back.

## Screenshots

The animation steps through the menu on a LaTeX journal with one master index file, one file per month, and one file per day.

![Stepping through the TOC menu from cascading menus to parent navigation](images/toc-navigation.gif)

### Cascading menus

The month file `December2026.tex` is open.
Each day is a submenu, and each daily file adds its own subsections, so the menu reaches three levels down into the included files.
`Parent:` and `Master:` sit at the top of the menu.

![Cascading TOC menus reaching into a daily entry](images/cascadingMenus.png)

### Opening an empty template

The daily file for December 15 is still an empty template with no headings.
The **December 15** submenu therefore offers a `File:` item that opens the file directly.

![A File: item that opens an empty daily template](images/accessingEmptyTemplate.png)

### Moving up from a daily file

From the empty daily file, the menu has no headings to list, but `Parent:` jumps to its `\input` line in the month file and `Master:` jumps to the top file of the document.

![Parent and Master items in an empty daily file](images/parentOfEmptyFile.png)

### Moving up from a month file

From the month file, `Parent:` returns to the `\include` line in the index file `0AAAcontents.tex`.

![Parent item in the month file pointing to the index file](images/parentOfIndexFile.png)

The screenshots are licensed separately from the code (see [License](#license)).

## Requirements

- GNU Emacs 28.1 or later.
- [AUCTeX](https://www.gnu.org/software/auctex/) is recommended. The built-in `latex-mode` also works, but without AUCTeX the current file is treated as the master file.

There are no other package dependencies.

## Installation

### package.el and MELPA

Add MELPA to your package archives if it is not there already.

```elisp
(require 'package)
(add-to-list 'package-archives
             '("melpa" . "https://melpa.org/packages/") t)
(package-initialize)
```

Then install the package.

```
M-x package-refresh-contents RET
M-x package-install RET latex-index-pulldown RET
```

Turn the menu on in every TeX buffer.

```elisp
(add-hook 'TeX-mode-hook #'latex-index-pulldown-mode)
```

### use-package

```elisp
(use-package latex-index-pulldown
  :ensure t
  :hook (TeX-mode . latex-index-pulldown-mode))
```

Emacs 30 users can install directly from GitHub with the built-in `:vc` keyword.

```elisp
(use-package latex-index-pulldown
  :vc (:url "https://github.com/MooersLab/latex-index-pulldown-el")
  :hook (TeX-mode . latex-index-pulldown-mode))
```

### straight.el

```elisp
(straight-use-package
 '(latex-index-pulldown
   :type git :host github
   :repo "MooersLab/latex-index-pulldown-el"
   :files ("*.el" "*.texi")))

(add-hook 'TeX-mode-hook #'latex-index-pulldown-mode)
```

With `straight-use-package-by-default` set to `t`, use this form instead.

```elisp
(use-package latex-index-pulldown
  :straight (:host github :repo "MooersLab/latex-index-pulldown-el"
             :files ("*.el" "*.texi"))
  :hook (TeX-mode . latex-index-pulldown-mode))
```

### Manual installation

```sh
git clone https://github.com/MooersLab/latex-index-pulldown-el.git \
    ~/.emacs.d/site-lisp/latex-index-pulldown-el
cd ~/.emacs.d/site-lisp/latex-index-pulldown-el
make            # byte-compile, run the tests and build the Info manual
```

Then add these lines to your init file.

```elisp
(add-to-list 'load-path "~/.emacs.d/site-lisp/latex-index-pulldown-el")
(require 'latex-index-pulldown)
(add-hook 'TeX-mode-hook #'latex-index-pulldown-mode)
```

## Quick start

1. Install the package with one of the methods above.
2. Open the master `.tex` file of a document, or any chapter file whose `TeX-master` points to it.
3. Click **TOC** in the menu bar, or right-click in the buffer and open **Table of Contents**.
4. Choose a heading, figure or table. Press `C-x C-@` to jump back.
5. In an included file, choose `Parent:` or `Master:` at the top of the menu to move up the document.

Use `TeX-mode-hook` rather than `LaTeX-mode-hook`.
AUCTeX opens a file that holds only `\include` lines in plain TeX mode, and `TeX-mode-hook` runs in both modes.

## Usage

| Command | What it does |
|---|---|
| `latex-index-pulldown-mode` | Minor mode that adds the menu-bar menu and the context-menu entry. |
| `latex-index-pulldown-popup` | Pops up the menu at point or at the mouse. Bind it to a key for keyboard use. |
| `latex-index-pulldown-show-outline` | Lists the parsed outline in a `*LaTeX outline*` buffer. |
| `latex-index-pulldown-clear-cache` | Forgets parsed documents so that the next menu rereads every file. |

To open the menu from the keyboard, bind the popup command.

```elisp
(with-eval-after-load 'latex-index-pulldown
  (define-key latex-index-pulldown-mode-map (kbd "C-c C-o")
              #'latex-index-pulldown-popup))
```

## Customization

Run `M-x customize-group RET latex-index-pulldown RET` to see every option.

| Option | Default | Meaning |
|---|---|---|
| `latex-index-pulldown-float-placement` | `both` | Show figures and tables `inline` under headings, in `separate` lists, `both`, or `nil` for neither. |
| `latex-index-pulldown-show-files` | `empty` | Add a `File:` item for included files with no headings (`empty`), for `all` files, or `nil` for none. |
| `latex-index-pulldown-show-parents` | `t` | Show `Parent:` and `Master:` items that move up to the including files. |
| `latex-index-pulldown-search-parent-levels` | `4` | Parent folders to search for an included file, and for the file that includes the current one. |
| `latex-index-pulldown-title-width` | `60` | Longest menu label before truncation. |
| `latex-index-pulldown-menu-title` | `"TOC"` | Title of the menu-bar menu. |
| `latex-index-pulldown-context-menu-title` | `"Table of Contents"` | Label of the context-menu submenu. |
| `latex-index-pulldown-context-menu-position` | `top` | Put the submenu at the `top` or `bottom` of the context menu. |
| `latex-index-pulldown-enable-context-menu-mode` | `t` | Turn on `context-menu-mode` with the minor mode. |
| `latex-index-pulldown-section-levels` | `\part` to `\subparagraph` | Sectioning commands and their nesting levels. |
| `latex-index-pulldown-figure-environments` | `figure`, `figure*`, ... | Environments listed as figures. |
| `latex-index-pulldown-table-environments` | `table`, `table*`, ... | Environments listed as tables. |
| `latex-index-pulldown-verbatim-environments` | `verbatim`, `minted`, ... | Environments whose bodies are skipped. |
| `latex-index-pulldown-include-commands` | `input`, `include`, `subfile` | Commands followed into other files. |
| `latex-index-pulldown-after-jump-hook` | `nil` | Hook run after each jump. |

## Info manual

The package ships a Texinfo manual, `latex-index-pulldown.texi`.
MELPA and straight.el build and register it for you, and it appears under `C-h i` as **LaTeX Index Pulldown**.

After a manual installation, build it with `make info` and tell Info where to find it.

```elisp
(with-eval-after-load 'info
  (add-to-list 'Info-directory-list
               "~/.emacs.d/site-lisp/latex-index-pulldown-el"))
```

Open it with `C-h i m LaTeX Index Pulldown RET` or `M-x info-display-manual RET latex-index-pulldown RET`.
`make html` and `make pdf` build web and print versions.

## Running the tests

The test suite uses ERT and runs in batch mode against the fixture documents in `test/fixture/`.

```sh
make test       # run the ERT tests
make compile    # byte-compile with warnings treated as errors
make checkdoc   # check the documentation strings
make lint       # compile and checkdoc together
make info       # build the Info manual and its dir file
make            # compile, test and build the manual
make clean      # remove generated files
```

Set `EMACS` to test another Emacs build, for example `make test EMACS=/Applications/Emacs.app/Contents/MacOS/Emacs`.
GitHub Actions runs the same targets on Emacs 28, 29, 30 and the development snapshot.

## Troubleshooting

| Symptom | Fix |
|---|---|
| No **TOC** menu in a file that holds only `\include` lines | Use `TeX-mode-hook` instead of `LaTeX-mode-hook`. |
| Some included files are missing | Check that the `\include` path can be found from the master folder, and raise `latex-index-pulldown-search-parent-levels` if the compile folder is higher up. |
| No `Parent:` item in an included file | The parent is searched for in the current folder and up to `latex-index-pulldown-search-parent-levels` folders above it. Raise that value if the parent lives higher up. |
| The menu shows old titles | Run `M-x latex-index-pulldown-clear-cache`. |
| `void-function` error at startup | Load the package before calling it, for example with `(require 'latex-index-pulldown)` or a `use-package` form. |

See the *Troubleshooting* chapter of the Info manual for more.

## Contributing

Bug reports and pull requests are welcome on the [issue tracker](https://github.com/MooersLab/latex-index-pulldown-el/issues).
Please run `make lint test` before you open a pull request, and add a test for any bug you fix.

## License

- **Code.** `latex-index-pulldown.el`, the tests and the manual are licensed under the [GNU General Public License, version 3 or later](LICENSE). MELPA requires a GPL-compatible license, and GPL v3 or later is the usual choice for Emacs packages.
- **Images.** The screenshots and the animation in `images/` are licensed under the [Creative Commons Attribution 4.0 International License](images/LICENSE) (CC BY 4.0).

Copyright (C) 2026 Blaine Mooers.

## Acknowledgments

The context-menu design follows the approach of [Anju](https://github.com/kickingvegas/anju) by Charles Choi.
Thanks to the AUCTeX developers for `TeX-master` and the rest of the LaTeX editing environment in Emacs.
