emacs-pdb
=========

pdb-mode is a GNU Emacs major mode for editing Protein Data Bank (PDB)
formatted files. It requires GNU Emacs 28.1 or newer.

Read more on implemented functions https://crystal.scb.uwa.edu.au/charlie/software/pdb-mode/

(@mmagnus: I'm not an author of this code, I just updated it slightly, fixed it in 2020, all credits go to Charlie Bond & David Love, I asked Charles S. Bond if I can share it and he was OK with that ;-)

## emacs-pdb-mode & rna-tools

rna-tools can be used side-by-side https://github.com/mmagnus/emacs-pdb-mode to edit files structural files in the PDB format.

http://rna-tools.readthedocs.io/en/latest/emacs.html

## Install
My installation config:

      ;; pdb-mode.el
      (add-to-list 'load-path "~/.emacs.d/plugins/pdb-mode")
      (autoload 'pdb-mode "pdb-mode" nil t)
      (setq pdb-rasmol-name "/usr/bin/pymol")
      (add-to-list 'auto-mode-alist '("\\.pdb\\'" . pdb-mode))

## Optional pdb-tools integration

Install the external `pdb-tools` command-line suite separately:

    pip install pdb-tools

Then set `pdb-tools-directory` if the executables are not found
automatically:

    (setq pdb-tools-directory "/path/to/bin")

Inside a PDB buffer, `C-c C-p` or `M-x pdb-tools` opens a transient menu.
Editing commands apply to the active region, or to the whole buffer when no
region is active. Report commands display their output in a separate
`*pdb-tools: ...*` buffer. The integration invokes external executables and
does not redistribute pdb-tools source code.

Multi-file actions (`merge`, `intersect`, `mkensemble`) prompt for a second
PDB file and replace the active region/buffer with the combined result.
Split actions (`splitchain`, `splitmodel`, `splitseg`) prompt for an output
directory and write files there. `tocif` displays mmCIF output, `fromcif`
opens converted PDB in `pdb-mode`, `fetch` downloads via pdb-tools, and
`head` keeps the first N coordinate records.

## How to customize the colors?
You can play around with:

    (make-face 'pdb-key1-face)
    (set-face-background 'pdb-key1-face "dim gray")
    (make-face 'pdb-comment-face)
    (set-face-foreground 'pdb-comment-face "dark gray")

.. a full list of Emacs color you can get by typing `M-x list-colors-display`.

Select a residue:

![screenshot](doc/screenshota.png)

.. change Chain ID:

![screenshot](doc/screenshotc.png)

Send a part of the PDB file directly to PyMOL:

![screenshot](doc/screenshotb.png)
