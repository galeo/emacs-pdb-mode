;; pdb-mode.el --- Major mode for editing Protein Data Bank files  -*- lexical-binding: t; -*-

;; Copyright (C) 1997 Charlie Bond, University of Sydney
;;               2000-2002 Charlie Bond, University of Dundee
;;               2000 David Love, CLRC Daresbury Laboratory (marked sections)
;;               2024 Yuwei Tian, <fishtai0[at]gmail.com>

;; Author: C.S.Bond@dundee.ac.uk
;; X-URL: http://stein.bioch.dundee.ac.uk/~charlie/scripts/pdb-mode.el
;; Version: Major update Jan 2002
;; Keywords: data
;; Package-Requires: ((emacs "28.1"))

;; This file is not part of GNU Emacs.

;; This file is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation; either version 2, or (at your option)
;; any later version.

;; This file is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; PDB mode is set up to do a few useful things to PDB (protein databank
;; format) files.
;; Other programs (MOLEMAN and PDBSET etc) do all this and more, but not
;; within an editor.

;; To take benefit of the PDB mode, add the following
;; line to your .emacs (or get your sysadmin to
;; add it to the site-start.el) and visit a pdb file.
;;
;; (load-file "/path/to/pdb-mode.el")
;; (setq pdb-pymol-executable "/usr/bin/pymol")
;; (add-to-list 'auto-mode-alist
;;              (cons (rx "." (or "pdb" "PDB") eol) #'pdb-mode))
;;

;;; Code:

(require 'easymenu)
(require 'rx)
(require 'elec-pair)
(defconst pdb--re-atom-hetatm
  (rx bol (or "ATOM  " "HETATM"))
  "Regexp matching ATOM/HETATM records with spaced ATOM prefix.")
(defconst pdb--re-atom-hetatm-nospace
  (rx bol (or "ATOM" "HETATM"))
  "Regexp matching ATOM/HETATM records without ATOM trailing spaces.")
(defconst pdb--re-atom-hetatm-anisou
  (rx bol (or "ATOM  " "HETATM" "ANISOU"))
  "Regexp matching ATOM/HETATM/ANISOU records.")
(defconst pdb--re-atom-hetatm-anisou-nospace
  (rx bol (or "ATOM" "HETATM" "ANISOU"))
  "Regexp matching ATOM/HETATM/ANISOU records without ATOM spaces.")
(defconst pdb--re-atom-hetatm-anisou-ter
  (rx bol (or "ATOM" "HETATM" "ANISOU" "TER   "))
  "Regexp matching coordinate records ending in TER.")
(defconst pdb--re-atom-hetatm-ter-anisou
  (rx bol (or "ATOM" "HETATM" "TER   " "ANISOU"))
  "Regexp matching coordinate and TER records.")
(defconst pdb--re-atom-hetatm-anisou-ter-nospace
  (rx bol (or "ATOM" "HETATM" "ANISOU" "TER"))
  "Regexp matching coordinate records and TER.")
(defconst pdb--re-atom (rx bol "ATOM") "Regexp matching ATOM record.")
(defconst pdb--re-hetatm (rx bol "HETATM") "Regexp matching HETATM record.")
(defconst pdb--re-cryst1 (rx bol "CRYST1") "Regexp matching CRYST1 record.")
(defconst pdb--re-bol-nonl (rx bol nonl) "Regexp matching one character.")
(defconst pdb--re-end-word (rx bol "END" word-end)
  "Regexp matching an END record line.")
(defconst pdb--number-regexp
  (rx bos
      (optional (or "-" "+"))
      (or (seq (one-or-more (any "0-9"))
               (optional (seq "." (zero-or-more (any "0-9")))))
          (seq "." (one-or-more (any "0-9"))))
      eos)
  "Regexp matching a signed integer or decimal number.")



;; Initialize menu and hooks
(defvar-keymap pdb-mode-map
  :doc "Keymap used when pdb-mode is active."
  ;; Bind C-mouse2 to select clicked residue
  "C-<down-mouse-2>" #'pdb-sub-mouse-cmouse2
  ;; Bind C-M-mouse2 to select clicked chain
  "C-M-<down-mouse-2>" #'pdb-sub-mouse-cmmouse2
  ;; Redefine some keys for easy navigation
  "<tab>" #'move-to-tab-stop
  "C-<tab>" #'move-to-tab-stop
  "M-n" #'pdb-forward-residue
  "M-p" #'pdb-back-residue
  "C-c C-p" #'pdb-tools
  "C-c C-f" #'pdb-fold-toggle
  "C-c C-v" #'pdb-validate-file
  "C-c C-i" #'pdb-insert-template
  "C-M-n" #'pdb-forward-chain
  "C-M-p" #'pdb-back-chain)


(easy-menu-define pdb-mode-menu pdb-mode-map
  "Emacs menu for PDB mode."
  '("PDB"
    ("Select ..."
     ["Select chain"                 pdb-select-chain  t]
     ["Select current chain"         (pdb-select-chain "")  t]
     ["Select current residue"       pdb-select-residue  t]
     ["Select zone of residues"      pdb-select-zone  t])
    ("Navigate"
     ["Jump to next residue"         pdb-forward-residue  t]
     ["Jump to previous residue"     pdb-back-residue  t]
     ["Jump to next chain"           pdb-forward-chain  t]
     ["Jump to previous chain"       pdb-back-chain  t])
    ("Change Values"
     ["Set alternate conformer"      pdb-change-alternate  t]
     ["Set B-factor"                 pdb-change-bfactor  t]
     ["Set chain ID"                 pdb-change-chain  t]
     ["Set atom name"                pdb-change-name  t]
     ["Set occupancy"                pdb-change-occu  t]
     ["Set residue number"           pdb-change-residue  t]
     ["Set SEGID"                    pdb-change-segid  t]
     ["Set residue type"             pdb-change-type  t]
     ["Mutate residue(s)"            pdb-change-mutate t]
     ["Convert frac->orth"           pdb-change-frac2orth  t]
     ["Convert orth->frac"           pdb-change-orth2frac  t])
    ("Increment Values"
     ["Add value to B-factor"        pdb-increment-bfactor  t]
     ["Change centroid"              pdb-increment-centroid  t]
     ["Add value to residue number"  pdb-increment-residue  t]
     ["Add vector to xyz (orthogonal)" pdb-increment-xyz  t]
     ["Add vector to xyz (fractional)" pdb-increment-fractional  t]
     ["Scale coordinates"            pdb-scale-xyz  t]
     ["Scale B-factors"              pdb-scale-bfactor  t]
     ["Rotate xyz by 3x3 matrix"     pdb-increment-matrix  t]
     ["Rotate xyz by Euler triplet"  pdb-increment-euler  t])
    ("Renumber"
     ["Consecutive atom numbers"     pdb-renumber-atoms  t]
     ["Consecutive water residue numbers" pdb-renumber-waters  t])
    ("Tidy Up"
     ["Remove non-protein atoms"       pdb-tidy-amino  t]
     ["Convert ATOM -> HETATM"       pdb-tidy-atom2hetatm  t]
     ["Reduce to CA only"            pdb-tidy-ca  t]
     ["Remove hydrogens"         pdb-tidy-dehydrogenate  t]
     ["Convert HETATM -> ATOM"       pdb-tidy-hetatm2atom  t]
     ["Cut back to poly-ALA/GLY"         pdb-tidy-polyalanine  t]
     ["Remove all but ATOM/HETATM records" pdb-tidy-xyz  t])
    ("New ..."
     ["amino acid(s)"        pdb-new-sequence t]
     ["DNA base(s)"          pdb-new-dnaseq t]
     ["RNA base(s)"          pdb-new-rnaseq t]
     ["DNA/RNA single base"  pdb-new-base t]
     ["PDB entry"           pdb-new-pdb t])
    ("Insert Record"
     ["Header" (pdb-insert-template "header") t]
     ["Title" (pdb-insert-template "title") t]
     ["Compound" (pdb-insert-template "compnd") t]
     ["Source" (pdb-insert-template "source") t]
     ["ATOM" (pdb-insert-template "atom") t]
     ["HETATM" (pdb-insert-template "hetatm") t]
     ["MODEL/ENDMDL" (pdb-insert-template "model") t]
     ["HELIX" (pdb-insert-template "helix") t]
     ["SHEET" (pdb-insert-template "sheet") t]
     ["SSBOND" (pdb-insert-template "ssbond") t]
     ["CRYST1" (pdb-insert-template "cryst1") t]
     ["CONECT" (pdb-insert-template "conect") t]
     ["TER" (pdb-insert-template "ter") t]
     ["END" (pdb-insert-template "end") t]
     ["REMARK" (pdb-insert-template "remark") t])
    ("Colors"
     ["Configure residue color..." pdb-configure-residue-colors t]
     ["Configure field color..." pdb-configure-field-colors t]
     ["Toggle face bold..." pdb-toggle-face-bold t]
     ["Reset PDB colors" pdb-reset-colors t]
     ["Toggle highlighting" pdb-toggle-highlighting t])
    ("Miscellaneous"
     ["  Open in PyMOL"     pdb-view  t]
     ["  pdb-tools ..."    pdb-tools t]
     ["  Validate file"    pdb-validate-file t]
     ["  Toggle fold at point" pdb-fold-toggle t]
     ["  Fold all sections" pdb-fold-all t]
     ["  Unfold all sections" pdb-unfold-all t]
     ["  Toggle Fontification"
      (font-lock-mode)
      :style toggle
      :selected font-lock-mode])))

;; initialize some variables
(defvar-local pdb-start-user-region nil)
(defvar-local pdb-end-user-region nil)
(defvar pdb-pymol-executable "pymol"
  "Executable name or full path to PyMOL.

A bare command name is sufficient if `pymol' is in `exec-path'.
Paths containing spaces are passed directly; do not shell-quote them.")

;; Setup unit cell data - used for fractional coordinates
(defvar-local pdb-cell-local (make-list 6 0))
(defvar-local pdb-spacegroup-local "")
(defvar-local pdb-orth2frac-local (make-list 9 0))
(defvar-local pdb-frac2orth-local (make-list 9 0))

;; Some necessary data
(defconst pdb-amino-lookup
  '(("A" . "ALA")
    ("C" . "CYS")
    ("D" . "ASP")
    ("E" . "GLU")
    ("F" . "PHE")
    ("G" . "GLY")
    ("H" . "HIS")
    ("I" . "ILE")
    ("K" . "LYS")
    ("L" . "LEU")
    ("M" . "MET")
    ("N" . "ASN")
    ("P" . "PRO")
    ("Q" . "GLN")
    ("R" . "ARG")
    ("S" . "SER")
    ("T" . "THR")
    ("V" . "VAL")
    ("W" . "TRP")
    ("Y" . "TYR"))
  "Lookup table to convert single-letter to three-letter amino acid codes.")

(defconst pdb-record-lookup
  '(("ALA" .
	 "ATOM      2  CB  ALA A   1      -0.532  -0.774  -1.196  1.00 20.00           C\n")
	("ARG" .
	 "ATOM      1  CB  ARG A   1      -0.526  -0.779  -1.207  1.00 20.00           C
ATOM      1  CG  ARG A   1      -2.041  -0.900  -1.254  1.00 20.00           C
ATOM      1  CD  ARG A   1      -2.494  -1.684  -2.476  1.00 20.00           C
ATOM      1  NE  ARG A   1      -3.946  -1.811  -2.537  1.00 20.00           N
ATOM      1  CZ  ARG A   1      -4.600  -2.437  -3.509  1.00 20.00           C
ATOM      1  NH1 ARG A   1      -3.929  -3.023  -4.492  1.00 20.00           N
ATOM      1  NH2 ARG A   1      -5.923  -2.518  -3.476  1.00 20.00           N\n")
	("ASN" .
	 "ATOM      1  CB  ASN A   1      -0.526  -0.778  -1.208  1.00 20.00           C
ATOM      1  CG  ASN A   1      -2.037  -0.888  -1.218  1.00 20.00           C
ATOM      1  OD1 ASN A   1      -2.638  -1.406  -0.276  1.00 20.00           O
ATOM      1  ND2 ASN A   1      -2.663  -0.345  -2.255  1.00 20.00           N\n")
	("ASP" .
	 "ATOM      1  CB  ASP A   1      -0.526  -0.779  -1.207  1.00 20.00           C
ATOM      1  CG  ASP A   1      -2.039  -0.881  -1.221  1.00 20.00           C
ATOM      1  OD1 ASP A   1      -2.585  -1.504  -2.156  1.00 20.00           O
ATOM      1  OD2 ASP A   1      -2.680  -0.356  -0.287  1.00 20.00           O\n")
	("CYS" .
	 "ATOM      1  CB  CYS A   1      -0.526  -0.779  -1.207  1.00 20.00           C
ATOM      1  SG  CYS A   1      -2.327  -0.928  -1.273  1.00 20.00           S\n")
	("GLN" .
	 "ATOM      1  CB  GLN A   1      -0.526  -0.778  -1.208  1.00 20.00           C
ATOM      1  CG  GLN A   1      -2.039  -0.907  -1.254  1.00 20.00           C
ATOM      1  CD  GLN A   1      -2.522  -1.683  -2.462  1.00 20.00           C
ATOM      1  OE1 GLN A   1      -2.803  -1.106  -3.513  1.00 20.00           O
ATOM      1  NE2 GLN A   1      -2.663  -2.995  -2.307  1.00 20.00           N\n")
	("GLU" .
	 "ATOM      1  CB  GLU A   1      -0.525  -0.778  -1.208  1.00 20.00           C
ATOM      1  CG  GLU A   1      -2.039  -0.902  -1.255  1.00 20.00           C
ATOM      1  CD  GLU A   1      -2.523  -1.677  -2.465  1.00 20.00           C
ATOM      1  OE1 GLU A   1      -2.792  -1.045  -3.508  1.00 20.00           O
ATOM      1  OE2 GLU A   1      -2.679  -2.911  -2.359  1.00 20.00           O\n")
	("GLY" .
	 "")
	("HIS" .
	 "ATOM      1  CB  HIS A   1      -0.525  -0.779  -1.208  1.00 20.00           C
ATOM      1  CG  HIS A   1      -2.017  -0.903  -1.245  1.00 20.00           C
ATOM      1  ND1 HIS A   1      -2.826   0.022  -1.867  1.00 20.00           N
ATOM      1  CE1 HIS A   1      -4.089  -0.341  -1.737  1.00 20.00           C
ATOM      1  NE2 HIS A   1      -4.129  -1.468  -1.049  1.00 20.00           N
ATOM      1  CD2 HIS A   1      -2.846  -1.841  -0.728  1.00 20.00           C\n")
	("ILE" .
	 "ATOM      1  CB  ILE A   1      -0.504  -0.800  -1.215  1.00 20.00           C
ATOM      1  CG1 ILE A   1      -2.032  -0.886  -1.201  1.00 20.00           C
ATOM      1  CG2 ILE A   1       0.111  -2.191  -1.229  1.00 20.00           C
ATOM      1  CD1 ILE A   1      -2.612  -1.659  -2.365  1.00 20.00           C\n")
	("LEU" .
	 "ATOM      1  CB  LEU A   1      -0.525  -0.777  -1.209  1.00 20.00           C
ATOM      1  CG  LEU A   1      -2.045  -0.935  -1.304  1.00 20.00           C
ATOM      1  CD1 LEU A   1      -2.727   0.424  -1.304  1.00 20.00           C
ATOM      1  CD2 LEU A   1      -2.425  -1.730  -2.544  1.00 20.00           C\n")
	("LYS" .
	 "ATOM      1  CB  LYS A   1      -0.526  -0.781  -1.206  1.00 20.00           C
ATOM      1  CG  LYS A   1      -2.041  -0.890  -1.262  1.00 20.00           C
ATOM      1  CD  LYS A   1      -2.494  -1.671  -2.486  1.00 20.00           C
ATOM      1  CE  LYS A   1      -4.008  -1.792  -2.534  1.00 20.00           C
ATOM      1  NZ  LYS A   1      -4.466  -2.556  -3.727  1.00 20.00           N\n")
	("MET" .
	 "ATOM      1  CB  MET A   1      -0.525  -0.780  -1.206\
  1.00 20.00           C\n\
ATOM      1  CG  MET A   1      -2.039  -0.908  -1.252\
  1.00 20.00           C\n\
ATOM      1  SD  MET A   1      -2.617  -1.831  -2.688\
  1.00 20.00           S\n\
ATOM      1  CE  MET A   1      -4.389  -1.785  -2.430\
  1.00 20.00           C\n")
	("PHE" .
	 "ATOM      1  CB  PHE A   1      -0.525  -0.779  -1.208  1.00 20.00           C
ATOM      1  CG  PHE A   1      -2.023  -0.890  -1.253  1.00 20.00           C
ATOM      1  CD1 PHE A   1      -2.784   0.081  -1.880  1.00 20.00           C
ATOM      1  CE1 PHE A   1      -4.161  -0.024  -1.934  1.00 20.00           C
ATOM      1  CZ  PHE A   1      -4.794  -1.087  -1.322  1.00 20.00           C
ATOM      1  CE2 PHE A   1      -4.048  -2.050  -0.672  1.00 20.00           C
ATOM      1  CD2 PHE A   1      -2.672  -1.940  -0.624  1.00 20.00           C\n")
	("PRO" .
	 "ATOM      1  CB  PRO A   1      -0.525  -0.582  -1.313  1.00 20.00           C
ATOM      1  CG  PRO A   1      -1.785   0.165  -1.573  1.00 20.00           C
ATOM      1  CD  PRO A   1      -1.548   1.557  -1.063  1.00 20.00           C\n")
	("SER" .
	 "ATOM      1  CB  SER A   1      -0.526  -0.778  -1.207  1.00 20.00           C
ATOM      1  OG  SER A   1      -0.146  -0.155  -2.421  1.00 20.00           O\n")
	("THR" .
	 "ATOM      1  CB  THR A   1      -0.504  -0.800  -1.216  1.00 20.00           C
ATOM      1  OG1 THR A   1      -0.087  -0.151  -2.424  1.00 20.00           O
ATOM      1  CG2 THR A   1      -2.021  -0.899  -1.197  1.00 20.00           C\n")
	("TRP" .
	 "ATOM      1  CB  TRP A   1      -0.525  -0.777  -1.208  1.00 20.00           C
ATOM      1  CG  TRP A   1      -2.019  -0.894  -1.243  1.00 20.00           C
ATOM      1  CD1 TRP A   1      -2.895  -0.028  -1.831  1.00 20.00           C
ATOM      1  NE1 TRP A   1      -4.184  -0.464  -1.649  1.00 20.00           N
ATOM      1  CE2 TRP A   1      -4.161  -1.635  -0.937  1.00 20.00           C
ATOM      1  CZ2 TRP A   1      -5.210  -2.445  -0.505  1.00 20.00           C
ATOM      1  CH2 TRP A   1      -4.888  -3.567   0.205  1.00 20.00           C
ATOM      1  CZ3 TRP A   1      -3.556  -3.890   0.499  1.00 20.00           C
ATOM      1  CE3 TRP A   1      -2.514  -3.089   0.069  1.00 20.00           C
ATOM      1  CD2 TRP A   1      -2.814  -1.925  -0.646  1.00 20.00           C\n")
	("TYR" .
	 "ATOM      1  CB  TYR A   1      -0.525  -0.779  -1.207  1.00 20.00           C
ATOM      1  CG  TYR A   1      -2.033  -0.894  -1.254  1.00 20.00           C
ATOM      1  CD1 TYR A   1      -2.799   0.051  -1.923  1.00 20.00           C
ATOM      1  CE1 TYR A   1      -4.177  -0.052  -1.971  1.00 20.00           C
ATOM      1  CZ  TYR A   1      -4.802  -1.121  -1.366  1.00 20.00           C
ATOM      1  CE2 TYR A   1      -4.061  -2.087  -0.720  1.00 20.00           C
ATOM      1  CD2 TYR A   1      -2.684  -1.975  -0.676  1.00 20.00           C
ATOM      1  OH  TYR A   1      -6.173  -1.228  -1.413  1.00 20.00           O\n")
	("VAL" .
	 "ATOM      1  CB  VAL A   1      -0.504  -0.802  -1.214  1.00 20.00           C
ATOM      1  CG1 VAL A   1       0.110  -2.194  -1.227  1.00 20.00           C
ATOM      1  CG2 VAL A   1      -2.023  -0.883  -1.206  1.00 20.00           C\n")
)
  "Lookup table of amino-acid fragment coordinates keyed by code.")


(defcustom pdb-nucleotide-5prime-phosphate nil
  "When non-nil, start inserted DNA/RNA sequences with 5'-phosphate."
  :type 'boolean
  :group 'pdb)

(defconst pdb-nucleotide-specs
  '(("DA" " DA" dna "A")
    ("DC" " DC" dna "C")
    ("DG" " DG" dna "G")
    ("DT" " DT" dna "T")
    ("A" "  A" rna "A")
    ("C" "  C" rna "C")
    ("G" "  G" rna "G")
    ("U" "  U" rna "U"))
  "Nucleotide specifications as (CODE RESNAME SUGAR BASE).
DNA codes use DA/DC/DG/DT with deoxyribose; RNA codes use
A/C/G/U with ribose.")

(defconst pdb-nucleotide-base-atoms
  '(("A" ("N9" 0.213 0.660 1.287)
      ("C4" 0.250 2.016 1.509)
      ("N3" 0.016 2.995 0.619)
      ("C2" 0.142 4.189 1.194)
      ("N1" 0.451 4.493 2.459)
      ("C6" 0.681 3.485 3.329)
      ("N6" 0.990 3.787 4.592)
      ("C5" 0.579 2.170 2.844)
      ("N7" 0.747 0.934 3.454)
      ("C8" 0.520 0.074 2.491))
    ("C" ("N1" 0.212 0.668 1.294)
      ("C6" 0.193 -0.043 2.462)
      ("C2" 0.374 2.055 1.315)
      ("O2" 0.388 2.673 0.240)
      ("N3" 0.511 2.687 2.504)
      ("C4" 0.491 1.984 3.638)
      ("N4" 0.631 2.649 4.788)
      ("C5" 0.328 0.569 3.645))
    ("G" ("N9" 0.214 0.659 1.283)
      ("C4" 0.254 2.014 1.509)
      ("N3" 0.034 2.979 0.591)
      ("C2" 0.142 4.190 1.110)
      ("N2" -0.047 5.269 0.336)
      ("N1" 0.444 4.437 2.427)
      ("C6" 0.676 3.459 3.389)
      ("O6" 0.941 3.789 4.552)
      ("C5" 0.562 2.154 2.846)
      ("N7" 0.712 0.912 3.448)
      ("C8" 0.498 0.057 2.485))
    ("T" ("N1" 0.214 0.668 1.296)
      ("C6" 0.171 -0.052 2.470)
      ("C2" 0.374 2.035 1.303)
      ("O2" 0.416 2.705 0.284)
      ("N3" 0.483 2.592 2.553)
      ("C4" 0.449 1.933 3.767)
      ("O4" 0.560 2.568 4.812)
      ("C5" 0.279 0.500 3.685)
      ("C7" 0.231 -0.299 4.949))
    ("U" ("N1" 0.212 0.676 1.281)
      ("C6" 0.195 -0.023 2.466)
      ("C2" 0.370 2.048 1.265)
      ("O2" 0.390 2.698 0.235)
      ("N3" 0.505 2.629 2.502)
      ("C4" 0.497 1.990 3.725)
      ("O4" 0.629 2.653 4.755)
      ("C5" 0.329 0.571 3.657)))
  "Nucleotide base atom coordinates keyed by base letter.")

(defconst pdb-nucleotide-phosphate-atoms
  '(("P" 0.224 -4.365 2.383)
    ("OP1" 1.336 -3.982 3.290)
    ("OP2" 0.278 -5.664 1.666))
  "Internal phosphate atom coordinates for nucleotide templates.")

(defconst pdb-nucleotide-terminal-phosphate-atoms
  (append pdb-nucleotide-phosphate-atoms
          '(("OP3" -0.700 -4.400 3.300)))
  "Terminal 5'-phosphate atom coordinates for nucleotide templates.")

(defconst pdb-nucleotide-sugar-atoms
  `((dna
     ("O5'" 0.042 -3.205 1.307)
     ("C5'" -1.014 -3.256 0.347)
     ("C4'" -0.913 -2.083 -0.600)
     ("O4'" -1.127 -0.853 0.133)
     ("C3'" 0.445 -1.932 -1.287)
     ("O3'" 0.272 -1.450 -2.624)
     ("C2'" 1.149 -0.891 -0.438)
     ("C1'" 0.000 0.000 0.000))
    (rna
     ("O5'" 0.042 -3.205 1.307)
     ("C5'" -1.014 -3.256 0.347)
     ("C4'" -0.913 -2.083 -0.600)
     ("O4'" -1.127 -0.853 0.133)
     ("C3'" 0.445 -1.932 -1.287)
     ("O3'" 0.272 -1.450 -2.624)
     ("C2'" 1.149 -0.891 -0.438)
     ("O2'" 2.000 -0.400 -0.200)
     ("C1'" 0.000 0.000 0.000)))
  "Nucleotide sugar atom coordinates for DNA and RNA templates.")

(defun pdb--nucleotide-spec (input)
  "Return (RESNAME SUGAR-CLASS BASE) for INPUT nucleotide code.
Accepts DNA codes DA/DC/DG/DT, RNA codes A/C/G/U, and T as DT."
  (let* ((key (upcase (string-trim input)))
         (spec (or (assoc-string key pdb-nucleotide-specs)
                   (and (equal key "T")
                        (assoc-string "DT" pdb-nucleotide-specs)))))
    (unless spec
      (user-error "ERROR[PDB]: Unknown nucleotide type %s" input))
    (cdr spec)))

(defun pdb--nucleotide-element (name)
  "Return the element symbol for nucleotide atom NAME."
  (let ((trimmed (string-trim name)))
    (string (upcase (aref trimmed 0)))))

(defun pdb--format-nucleotide-atom
    (serial atom-name res-name resseq x y z)
  "Format one nucleotide ATOM record as a PDB line."
  (concat
   "ATOM  "
   (format "%5d" serial)
   " "
   " "
   (format "%-3s" atom-name)
   " "
   res-name
   " "
   "A"
   (format "%4d" resseq)
   " "
   "   "
   (format "%8.3f" x)
   (format "%8.3f" y)
   (format "%8.3f" z)
   (format "%6.2f" 1.0)
   (format "%6.2f" 20.0)
   "      "
   "    "
   (format "%2s" (pdb--nucleotide-element atom-name))
   "  \n"))

(defun pdb--nucleotide-residue-text (spec resseq terminal)
  "Return PDB ATOM lines for nucleotide SPEC at RESSEQ.
TERMINAL may be `five-prime' to omit 5'-phosphate atoms,
`five-prime-phosphate' to insert a terminal 5'-phosphate, or nil
for an internal 5'-phosphorylated residue."
  (let* ((res-name (nth 0 spec))
         (sugar-class (nth 1 spec))
         (base (nth 2 spec))
         (phosphate (pcase terminal
                      ('five-prime nil)
                      ('five-prime-phosphate
                       pdb-nucleotide-terminal-phosphate-atoms)
                      (_ pdb-nucleotide-phosphate-atoms)))
         (sugar (cdr (assq sugar-class pdb-nucleotide-sugar-atoms)))
         (base-atoms (cdr (assoc base pdb-nucleotide-base-atoms)))
         (atoms (append phosphate sugar base-atoms))
         (serial 1)
         (out ""))
    (dolist (atom atoms)
      (setq out (concat
                 out
                 (pdb--format-nucleotide-atom
                  serial (nth 0 atom) res-name resseq
                  (nth 1 atom) (nth 2 atom) (nth 3 atom)))
            serial (1+ serial)))
    out))


;; Set up font lock
(defgroup pdb nil
  "Customization group for PDB mode."
  :group 'data
  :prefix "pdb-")

(defcustom pdb-font-lock-chunk-size 1500
  "Maximum characters to fontify at a time in PDB buffers."
  :type 'integer
  :group 'pdb)

(defvar pdb-mode-syntax-table
  (let ((table (make-syntax-table (standard-syntax-table))))
    (modify-syntax-entry ?_ "w" table)
    (modify-syntax-entry ?- "w" table)
    table)
  "Syntax table for `pdb-mode'.")

(defface pdb-key1-face
  '((t :inherit font-lock-constant-face))
  "Face used for PDB coordinate columns."
  :group 'pdb)

(defface pdb-comment-face
  '((t :inherit font-lock-comment-face))
  "Face used for PDB comments and metadata."
  :group 'pdb)

(defface pdb-record-face
  '((t :inherit font-lock-keyword-face))
  "Face used for PDB record names."
  :group 'pdb)

(defface pdb-header-face
  '((t :inherit font-lock-keyword-face))
  "Face used for PDB header record names."
  :group 'pdb)

(defface pdb-primary-face
  '((t :inherit font-lock-constant-face))
  "Face used for primary-structure record names."
  :group 'pdb)

(defface pdb-heterogen-face
  '((t :inherit font-lock-warning-face))
  "Face used for heterogen record names."
  :group 'pdb)

(defface pdb-secondary-face
  '((t :inherit font-lock-function-name-face))
  "Face used for secondary-structure record names."
  :group 'pdb)

(defface pdb-connectivity-annotation-face
  '((t :inherit font-lock-preprocessor-face))
  "Face used for connectivity-annotation record names."
  :group 'pdb)

(defface pdb-crystallographic-face
  '((t :inherit font-lock-type-face))
  "Face used for crystallographic record names."
  :group 'pdb)

(defface pdb-coordinate-record-face
  '((t :inherit font-lock-builtin-face))
  "Face used for coordinate-section record names."
  :group 'pdb)

(defface pdb-connectivity-face
  '((t :inherit font-lock-variable-name-face))
  "Face used for CONECT record names."
  :group 'pdb)

(defface pdb-bookkeeping-face
  '((t :inherit font-lock-negation-char-face))
  "Face used for bookkeeping record names."
  :group 'pdb)

(defface pdb-model-number-face
  '((t :inherit font-lock-constant-face))
  "Face used for MODEL/ENDMDL model numbers."
  :group 'pdb)

(defface pdb-number-face
  '((t :inherit font-lock-constant-face))
  "Face used for numeric fields outside coordinates."
  :group 'pdb)

(defface pdb-remark-number-face
  '((t :inherit font-lock-constant-face))
  "Face used for REMARK numbers."
  :group 'pdb)

(defface pdb-atom-index-face
  '((t :inherit font-lock-constant-face))
  "Face used for atom serial numbers."
  :group 'pdb)

(defface pdb-atom-name-face
  '((t :inherit font-lock-function-name-face))
  "Face used for atom names."
  :group 'pdb)

(defface pdb-altloc-face
  '((t :inherit font-lock-variable-name-face :slant italic))
  "Face used for alternate location indicators."
  :group 'pdb)

(defface pdb-chain-face
  '((t :inherit font-lock-type-face :weight bold))
  "Face used for chain identifiers."
  :group 'pdb)

(defface pdb-residue-number-face
  '((t :inherit font-lock-constant-face))
  "Face used for residue sequence numbers."
  :group 'pdb)

(defface pdb-icode-face
  '((t :inherit font-lock-variable-name-face))
  "Face used for residue insertion codes."
  :group 'pdb)

(defface pdb-coordinate-face
  '((t :inherit pdb-key1-face))
  "Face used for orthogonal coordinates."
  :group 'pdb)

(defface pdb-occupancy-face
  '((t :inherit font-lock-constant-face))
  "Face used for atom occupancy values."
  :group 'pdb)

(defface pdb-bfactor-face
  '((t :inherit font-lock-constant-face))
  "Face used for temperature factors."
  :group 'pdb)

(defface pdb-segment-face
  '((t :inherit font-lock-variable-name-face))
  "Face used for segment identifiers."
  :group 'pdb)

(defface pdb-element-face
  '((t :inherit font-lock-builtin-face))
  "Face used for element symbols."
  :group 'pdb)

(defface pdb-charge-face
  '((t :inherit font-lock-constant-face))
  "Face used for atom charges."
  :group 'pdb)

(defface pdb-residue-acidic-face
  '((t :inherit font-lock-warning-face))
  "Face used for acidic residues."
  :group 'pdb)

(defface pdb-residue-basic-face
  '((t :inherit font-lock-builtin-face))
  "Face used for basic residues."
  :group 'pdb)

(defface pdb-residue-polar-face
  '((t :inherit font-lock-function-name-face))
  "Face used for polar residues."
  :group 'pdb)

(defface pdb-residue-nonpolar-face
  '((t :inherit font-lock-constant-face))
  "Face used for nonpolar residues."
  :group 'pdb)

(defface pdb-residue-aromatic-face
  '((t :inherit font-lock-keyword-face))
  "Face used for aromatic residues."
  :group 'pdb)

(defface pdb-residue-special-face
  '((t :inherit font-lock-variable-name-face :weight bold))
  "Face used for special residues."
  :group 'pdb)

(defface pdb-residue-nucleotide-face
  '((t :inherit font-lock-preprocessor-face))
  "Face used for nucleotide residues."
  :group 'pdb)

(defface pdb-residue-ion-face
  '((t :inherit font-lock-negation-char-face :weight bold))
  "Face used for ion residues."
  :group 'pdb)

(defface pdb-residue-water-face
  '((t :inherit font-lock-type-face))
  "Face used for water residues."
  :group 'pdb)

(defface pdb-residue-other-face
  '((t :inherit font-lock-comment-face))
  "Face used for unknown residues."
  :group 'pdb)

(defcustom pdb-enable-flymake t
  "When non-nil, enable Flymake validation in `pdb-mode' buffers."
  :type 'boolean
  :group 'pdb)

(defcustom pdb-enable-electric-pairs t
  "When non-nil, enable automatic bracket/quote pairing in PDB buffers."
  :type 'boolean
  :group 'pdb)

(defconst pdb-record-category-faces
  '(("HEADER" . pdb-header-face)
    ("OBSLTE" . pdb-header-face)
    ("TITLE" . pdb-header-face)
    ("CAVEAT" . pdb-header-face)
    ("COMPND" . pdb-header-face)
    ("SOURCE" . pdb-header-face)
    ("KEYWDS" . pdb-header-face)
    ("EXPDTA" . pdb-header-face)
    ("AUTHOR" . pdb-header-face)
    ("REVDAT" . pdb-header-face)
    ("SPRSDE" . pdb-header-face)
    ("JRNL" . pdb-header-face)
    ("REMARK" . pdb-header-face)
    ("DBREF" . pdb-primary-face)
    ("SEQADV" . pdb-primary-face)
    ("SEQRES" . pdb-primary-face)
    ("MODRES" . pdb-primary-face)
    ("HET" . pdb-heterogen-face)
    ("HETATM" . pdb-heterogen-face)
    ("HETSYN" . pdb-heterogen-face)
    ("FORMUL" . pdb-heterogen-face)
    ("HELIX" . pdb-secondary-face)
    ("SHEET" . pdb-secondary-face)
    ("TURN" . pdb-secondary-face)
    ("SSBOND" . pdb-connectivity-annotation-face)
    ("LINK" . pdb-connectivity-annotation-face)
    ("HYDBND" . pdb-connectivity-annotation-face)
    ("SLTBRG" . pdb-connectivity-annotation-face)
    ("CISPEP" . pdb-connectivity-annotation-face)
    ("CRYST1" . pdb-crystallographic-face)
    ("ORIGX1" . pdb-crystallographic-face)
    ("ORIGX2" . pdb-crystallographic-face)
    ("ORIGX3" . pdb-crystallographic-face)
    ("SCALE1" . pdb-crystallographic-face)
    ("SCALE2" . pdb-crystallographic-face)
    ("SCALE3" . pdb-crystallographic-face)
    ("MTRIX1" . pdb-crystallographic-face)
    ("MTRIX2" . pdb-crystallographic-face)
    ("MTRIX3" . pdb-crystallographic-face)
    ("TVECT" . pdb-crystallographic-face)
    ("MODEL" . pdb-coordinate-record-face)
    ("ENDMDL" . pdb-coordinate-record-face)
    ("ATOM" . pdb-coordinate-record-face)
    ("TER" . pdb-coordinate-record-face)
    ("SIGATM" . pdb-coordinate-record-face)
    ("ANISOU" . pdb-coordinate-record-face)
    ("SIGUIJ" . pdb-coordinate-record-face)
    ("CONECT" . pdb-connectivity-face)
    ("MASTER" . pdb-bookkeeping-face)
    ("END" . pdb-bookkeeping-face))
  "Face used for each PDB record category.")

(defvar pdb--record-face-table
  (let ((table (make-hash-table :test #'equal)))
    (dolist (entry pdb-record-category-faces)
      (puthash (car entry) (cdr entry) table))
    table)
  "Hash table mapping PDB record names to category faces.")

(defconst pdb-auto-mode-patterns
  (list
   (cons (rx "#" (zero-or-more nonl) "." (or "pdb" "PDB") "."
             (zero-or-more nonl) "#" eol)
         'pdb-mode)
   (cons (rx (zero-or-more nonl) "." (or "pdb" "PDB") "."
             (zero-or-more nonl) eol)
         'pdb-mode)
   (cons (rx "." (or "pdb" "PDB") eol)
         'pdb-mode))
  "File name patterns associated with `pdb-mode'.")

(dolist (entry pdb-auto-mode-patterns)
  (add-to-list 'auto-mode-alist entry))

(defconst pdb-record-descriptions
  '(("HEADER" . "Classification, deposition date, and entry ID.")
    ("OBSLTE" . "Obsolete entries replaced by this entry.")
    ("TITLE" . "Description of the experiment or analysis.")
    ("CAVEAT" . "Warnings about the entry.")
    ("COMPND" . "Macromolecular contents of the entry.")
    ("SOURCE" . "Source of the macromolecule.")
    ("KEYWDS" . "Keywords describing the structure.")
    ("EXPDTA" . "Experimental technique(s) used to determine it.")
    ("AUTHOR" . "People responsible for the entry deposition.")
    ("REVDAT" . "Modification dates and revision history.")
    ("SPRSDE" . "Entries superseded by this entry.")
    ("JRNL" . "Primary citation for the structure.")
    ("REMARK" . "Comments about the entry and unusual features.")
    ("DBREF" . "Cross-references to sequence databases.")
    ("SEQADV" . "Conflicts between PDB and sequence database entries.")
    ("SEQRES" . "Amino acid or nucleic acid sequence of residues.")
    ("MODRES" . "Modifications to standard residues.")
    ("HET" . "Chemical formula for non-standard groups.")
    ("HETATM" . "Atomic coordinates for non-standard residues.")
    ("HETSYN" . "Synonym nomenclature for non-standard groups.")
    ("FORMUL" . "Chemical formula of the entry.")
    ("HELIX" . "Position and type of helices in the structure.")
    ("SHEET" . "Position and type of beta-sheets in the structure.")
    ("TURN" . "Position and type of turns in the structure.")
    ("SSBOND" . "Disulfide bonds between cysteine residues.")
    ("LINK" . "Connectivity not implied by the primary structure.")
    ("HYDBND" . "Hydrogen-bonding interactions.")
    ("SLTBRG" . "Sugar-base links between nucleotides.")
    ("CISPEP" . "Cis-peptide bonds.")
    ("CRYST1" . "Unit cell parameters and space group.")
    ("ORIGX1" . "Orthogonal coordinates origin X.")
    ("ORIGX2" . "Orthogonal coordinates origin Y.")
    ("ORIGX3" . "Orthogonal coordinates origin Z.")
    ("SCALE1" . "Fractional coordinate transformation X.")
    ("SCALE2" . "Fractional coordinate transformation Y.")
    ("SCALE3" . "Fractional coordinate transformation Z.")
    ("MTRIX1" . "Non-crystallographic symmetry transform X.")
    ("MTRIX2" . "Non-crystallographic symmetry transform Y.")
    ("MTRIX3" . "Non-crystallographic symmetry transform Z.")
    ("TVECT" . "Translation vector.")
    ("ATOM" . "Atomic coordinates for standard residues.")
    ("TER" . "End of a chain of residues.")
    ("SIGATM" . "Standard deviation of atomic coordinates.")
    ("ANISOU" . "Anisotropic temperature factors.")
    ("SIGUIJ" . "Standard deviation of anisotropic factors.")
    ("CONECT" . "Connectivity between atoms.")
    ("MODEL" . "Model serial number for multiple models.")
    ("ENDMDL" . "End of a model.")
    ("MASTER" . "Bookkeeping record for file integrity.")
    ("END" . "End of the PDB file."))
  "Hover descriptions for PDB record names.")

(defconst pdb-atom-format-example
  (concat "ATOM      1  N   ALA A   1      20.154   1.615 "
          " 12.321  1.00 11.91           N")
  "Example ATOM record shown in hover help.")

(defconst pdb-remark-descriptions
  '((465 . "MISSING RESIDUES - residues absent from the structure.")
    (470 . "ZERO OCCUPANCY - atoms with zero occupancy.")
    (475 . "ZERO OCCUPANCY ATOM DETAILS - details for such atoms.")
    (500 . "GEOMETRY AND STEREOCHEMISTRY - geometry checks.")
    (610 . "MISSING HETEROGENS - missing ligands or heteroatoms.")
    (620 . "METAL COORDINATION - metal coordination issues.")
    (2 . "RESOLUTION - experimental resolution information.")
    (3 . "REFINEMENT - structure refinement statistics."))
  "Hover descriptions for specific REMARK record numbers.")

(defconst pdb-residue-info
  '(("ALA" "Alanine" nonpolar "Nonpolar, hydrophobic")
    ("VAL" "Valine" nonpolar "Nonpolar, hydrophobic")
    ("LEU" "Leucine" nonpolar "Nonpolar, hydrophobic")
    ("ILE" "Isoleucine" nonpolar "Nonpolar, hydrophobic")
    ("MET" "Methionine" nonpolar "Nonpolar, hydrophobic")
    ("PHE" "Phenylalanine" aromatic "Aromatic, hydrophobic")
    ("TRP" "Tryptophan" aromatic "Aromatic, hydrophobic")
    ("TYR" "Tyrosine" aromatic "Aromatic, polar")
    ("PRO" "Proline" special "Cyclic, structural")
    ("GLY" "Glycine" special "Smallest, flexible")
    ("SER" "Serine" polar "Polar, hydroxyl group")
    ("THR" "Threonine" polar "Polar, hydroxyl group")
    ("CYS" "Cysteine" polar "Polar, disulfide bonds")
    ("ASN" "Asparagine" polar "Polar, amide group")
    ("GLN" "Glutamine" polar "Polar, amide group")
    ("ASP" "Aspartic acid" acidic "Negatively charged")
    ("GLU" "Glutamic acid" acidic "Negatively charged")
    ("LYS" "Lysine" basic "Positively charged")
    ("ARG" "Arginine" basic "Positively charged")
    ("HIS" "Histidine" basic "Positively charged at low pH")
    ("HID" "Histidine (delta protonated)" basic "Delta protonated")
    ("HIE" "Histidine (epsilon protonated)" basic "Epsilon protonated")
    ("HIP" "Histidine (doubly protonated)" basic "Doubly protonated")
    ("CYX" "Cysteine (disulfide bonded)" polar "Disulfide bond")
    ("CYM" "Cysteine (deprotonated)" polar "Deprotonated")
    ("DA" "Deoxyadenosine" nucleotide "DNA adenine")
    ("DT" "Deoxythymidine" nucleotide "DNA thymine")
    ("DG" "Deoxyguanosine" nucleotide "DNA guanine")
    ("DC" "Deoxycytidine" nucleotide "DNA cytosine")
    ("A" "Adenosine" nucleotide "RNA adenine")
    ("U" "Uridine" nucleotide "RNA uracil")
    ("G" "Guanosine" nucleotide "RNA guanine")
    ("C" "Cytidine" nucleotide "RNA cytosine")
    ("SOL" "Water" water "Water molecule")
    ("WAT" "Water" water "Water molecule")
    ("HOH" "Water" water "Water molecule")
    ("NA" "Sodium" ion "Sodium ion")
    ("CL" "Chloride" ion "Chloride ion")
    ("K" "Potassium" ion "Potassium ion")
    ("MG" "Magnesium" ion "Magnesium ion")
    ("CA" "Calcium" ion "Calcium ion")
    ("ZN" "Zinc" ion "Zinc ion"))
  "Known residue codes with name, class, and description.")

(defvar pdb--residue-info-table
  (let ((table (make-hash-table :test #'equal)))
    (dolist (entry pdb-residue-info)
      (puthash (car entry) entry table))
    table)
  "Hash table mapping residue codes to their descriptions.")

(defconst pdb-header-record-names
  '("HEADER" "OBSLTE" "TITLE" "CAVEAT" "COMPND" "SOURCE" "KEYWDS"
    "EXPDTA" "AUTHOR" "REVDAT" "SPRSDE" "JRNL")
  "PDB records that form the header block.")

(defconst pdb-missing-residue-patterns
  (list
   (rx "REMARK" (one-or-more " ") "465" (one-or-more " ")
       "MISSING" (one-or-more " ") "RESIDUE" (optional "S"))
   (rx "REMARK" (one-or-more " ") "465" (one-or-more " ")
       "THE" (one-or-more " ") "FOLLOWING" (one-or-more " ")
       "RESIDUE" (optional "S") (one-or-more " ") "WERE"
       (one-or-more " ") "NOT" (one-or-more " ") "LOCATED")
   (rx "REMARK" (one-or-more " ") "465" (one-or-more " ") "M"
       (one-or-more " ") "RES" (one-or-more " ") "C"
       (one-or-more " ") "SSSEQI")
   (rx "REMARK" (one-or-more " ") "465" (one-or-more " ")
       "MISSING" (one-or-more " ") "ATOM" (optional "S")))
  "REMARK 465 patterns that announce missing residues.")

(defconst pdb-missing-residue-detail-regexp
  (rx "REMARK" (one-or-more " ") "465" (one-or-more " ")
      (group (repeat 3 (any "A-Z")))
      (one-or-more " ")
      (group (any "A-Z"))
      (one-or-more " ")
      (group (one-or-more (any "0-9"))))
  "Regexp matching one REMARK 465 missing-residue detail line.")

(defconst pdb-structural-remark-patterns
  (list
   (cons (rx "REMARK" (one-or-more " ") "500" (one-or-more " ")
             "GEOMETRY" (one-or-more " ") "AND"
             (one-or-more " ") "STEREOCHEMISTRY")
         "geometry and stereochemistry issue")
   (cons (rx "REMARK" (one-or-more " ") "500" (one-or-more " ")
             "CLOSE" (one-or-more " ") "CONTACTS")
         "close contacts issue")
   (cons (rx "REMARK" (one-or-more " ") "470" (one-or-more " ")
             "ZERO" (one-or-more " ") "OCCUPANCY")
         "zero occupancy atoms")
   (cons (rx "REMARK" (one-or-more " ") "475" (one-or-more " ")
             "ZERO" (one-or-more " ") "OCCUPANCY")
         "zero occupancy atom details")
   (cons (rx "REMARK" (one-or-more " ") "610" (one-or-more " ")
             "MISSING" (one-or-more " ") "HETEROGENS")
         "missing heterogens or ligands")
   (cons (rx "REMARK" (one-or-more " ") "620" (one-or-more " ")
             "METAL" (one-or-more " ") "COORDINATION")
         "metal coordination issue"))
  "Regexps and messages for structural REMARK records.")

(defun pdb--line-columns (line start end)
  "Return substring of LINE from START to END, clamped to its length."
  (let ((end (min end (length line))))
    (if (<= end start)
        ""
      (substring line start end))))

(defun pdb--line-record (line)
  "Return the trimmed six-column PDB record name for LINE."
  (string-trim (pdb--line-columns line 0 6)))

(defun pdb--buffer-lines ()
  "Return a vector containing the lines of the current buffer."
  (vconcat
   (string-lines
    (buffer-substring-no-properties (point-min) (point-max)))))

(defun pdb--record-face (record)
  "Return the category face symbol for PDB RECORD name."
  (or (gethash record pdb--record-face-table)
      'pdb-record-face))

(defun pdb--match-blank-p (group)
  "Return non-nil if match GROUP is missing or contains only blanks."
  (let ((beg (match-beginning group))
        (end (match-end group)))
    (or (null beg)
        (save-excursion
          (goto-char beg)
          (skip-chars-forward " \t" end)
          (= (point) end)))))

(defun pdb--record-props ()
  "Return face and hover properties for the matched PDB record name."
  (save-match-data
    (list 'face (pdb--record-face (match-string 1))
          'help-echo (function pdb--help-echo))))

(defun pdb--atom-field-props (group face)
  "Return face and hover properties for atom field GROUP."
  (save-match-data
    (unless (pdb--match-blank-p group)
      (list 'face face 'help-echo (function pdb--help-echo)))))

(defun pdb--residue-props (group)
  "Return residue-class face and hover properties for GROUP."
  (save-match-data
    (unless (pdb--match-blank-p group)
      (let* ((code (upcase (string-trim (match-string group))))
             (info (gethash code pdb--residue-info-table))
             (type (or (nth 2 info) 'other))
             (face (intern (format "pdb-residue-%s-face" type))))
        (list 'face face 'help-echo (function pdb--help-echo))))))

(defun pdb--record-hover-text (record)
  "Return hover text for PDB RECORD name."
  (let ((desc (cdr (assoc record pdb-record-descriptions))))
    (when desc
      (concat record "\n\n" desc
              (if (member record '("ATOM" "HETATM"))
                  (concat "\n\nFormat:\n" pdb-atom-format-example)
                "")))))

(defun pdb--residue-hover-text (code)
  "Return hover text for residue CODE."
  (let* ((code (upcase (string-trim code)))
         (info (gethash code pdb--residue-info-table))
         (type (or (nth 2 info) 'other)))
    (unless (string-empty-p code)
      (concat "Residue name (columns 18-20)\n\n"
              "PDB residue " code
              (if info
                  (format " (%s)" (nth 1 info))
                " (unknown)")
              "\nType: " (symbol-name type)
              (if info
                  (concat "\n" (nth 3 info))
                "")))))

(defun pdb--hover-field (line start end description)
  "Return hover text for field START..END in LINE using DESCRIPTION."
  (let ((safe-end (min end (length line))))
    (when (< start safe-end)
      (let ((value (string-trim (substring line start safe-end))))
        (unless (string-empty-p value)
          (concat "PDB Atom Field\n\n" description
                  "\nValue: " value))))))

(defun pdb--atom-or-ter-hover-text (record line col)
  "Return hover text for ATOM/HETATM/TER field at COL in LINE.
RECORD is the PDB record name."
  (let ((terp (equal record "TER")))
    (cond
     ((and (>= col 6) (< col 11))
      (pdb--hover-field
       line 6 11
       (if terp
           "Terminating chain atom serial number (columns 7-11)"
         "Atom serial number (columns 7-11)")))
     ((and (>= col 12) (< col 16))
      (pdb--hover-field line 12 16 "Atom name (columns 13-16)"))
     ((= col 16)
      (pdb--hover-field line 16 17
                        "Alternate location indicator (column 17)"))
     ((and (>= col 17) (< col 20))
      (pdb--residue-hover-text (pdb--line-columns line 17 20)))
     ((= col 21)
      (pdb--hover-field
       line 21 22
       (if terp
           "Terminating chain identifier (column 22)"
         "Chain identifier (column 22)")))
     ((and (>= col 22) (< col 26))
      (pdb--hover-field
       line 22 26
       (if terp
           "Terminating chain residue number (columns 23-26)"
         "Residue sequence number (columns 23-26)")))
     ((= col 26)
      (pdb--hover-field
       line 26 27
       (if terp
           "Terminating chain insertion code (column 27)"
         "Insertion code (column 27)")))
     ((and (>= col 30) (< col 38))
      (pdb--hover-field
       line 30 38 "X coordinate in Angstroms (columns 31-38)"))
     ((and (>= col 38) (< col 46))
      (pdb--hover-field
       line 38 46 "Y coordinate in Angstroms (columns 39-46)"))
     ((and (>= col 46) (< col 54))
      (pdb--hover-field
       line 46 54 "Z coordinate in Angstroms (columns 47-54)"))
     ((and (>= col 54) (< col 60))
      (pdb--hover-field line 54 60 "Occupancy (columns 55-60)"))
     ((and (>= col 60) (< col 66))
      (pdb--hover-field line 60 66 "Temperature factor (columns 61-66)"))
     ((and (>= col 72) (< col 76))
      (pdb--hover-field line 72 76 "Segment identifier (columns 73-76)"))
     ((and (>= col 76) (< col 78))
      (pdb--hover-field line 76 78 "Element symbol (columns 77-78)"))
     ((and (>= col 78) (< col 80))
      (pdb--hover-field line 78 80 "Charge on the atom (columns 79-80)"))
     (t nil))))

(defun pdb--remark-field-hover-text (line)
  "Return hover text for REMARK metadata in LINE."
  (let ((match (string-match
                (rx "REMARK" (one-or-more " ")
                    (group (one-or-more (any "0-9"))))
                line)))
    (when match
      (pdb--remark-hover-text
       (string-to-number (match-string 1 line)) line))))

(defun pdb--help-echo (_window object pos)
  "Return PDB hover text for buffer OBJECT at POS."
  (when (bufferp object)
    (with-current-buffer object
      (save-excursion
        (goto-char (min (point-max) (max (point-min) pos)))
        (let* ((bol (line-beginning-position))
               (eol (line-end-position))
               (line (buffer-substring-no-properties bol eol))
               (record (pdb--line-record line))
               (col (- (point) bol)))
          (cond
           ((< col 6)
            (pdb--record-hover-text record))
           ((equal record "REMARK")
            (when (>= col 6)
              (pdb--remark-field-hover-text line)))
           ((member record '("ATOM" "HETATM" "TER"))
            (pdb--atom-or-ter-hover-text record line col))
           (t nil)))))))

(defun pdb--remark-missing-extra (line)
  "Return extra hover text for REMARK 465 LINE."
  (concat "\n\nImpact: missing residues may destabilize MD simulations; "
          "repair or model them before use."
          (when (string-match
                 pdb-missing-residue-detail-regexp line)
            (format "\nMissing residue: %s %s (chain %s)"
                    (match-string 1 line)
                    (match-string 3 line)
                    (match-string 2 line)))))

(defun pdb--remark-resolution-extra (line)
  "Return resolution hover text for a REMARK 2 LINE."
  (let ((match (string-match
                (rx "RESOLUTION" "." (zero-or-more " ")
                    (group (one-or-more (any "0-9.")))
                    (zero-or-more " ") "ANGSTROMS")
                line)))
    (when match
      (let* ((value (string-to-number (match-string 1 line)))
             (rating (cond ((<= value 1.5) "Excellent - very high resolution.")
                           ((<= value 2.0) "High resolution.")
                           ((<= value 2.5) "Medium resolution.")
                           ((<= value 3.0) "Medium-low resolution.")
                           (t "Low resolution; verify details carefully."))))
        (concat (format "\n\nResolution: %.2f A\n%s" value rating)
                "\n\nHigh-resolution structures (<= 2.0 A) suit precise "
                "analysis; low-resolution structures (> 3.0 A) need extra "
                "verification.")))))

(defun pdb--remark-refinement-extra (line)
  "Return refinement hover text for a REMARK 3 LINE."
  (let ((text ""))
    (when (string-match
           (rx "R" (one-or-more " ") "VALUE" (one-or-more " ")
               "(WORKING SET)" (zero-or-more " ") ":"
               (zero-or-more " ")
               (group (one-or-more (any "0-9."))))
           line)
      (let* ((value (string-to-number (match-string 1 line)))
             (rating (cond ((<= value 0.15) "Excellent")
                           ((<= value 0.20) "Good")
                           ((<= value 0.25) "Acceptable")
                           (t "High; accuracy may suffer"))))
        (setq text (concat text
                           (format "\n\nR-factor: %.3f\n%s"
                                   value rating)))))
    (when (string-match
           (rx "R" (one-or-more " ") "VALUE" (one-or-more " ")
               "(FREE)" (zero-or-more " ") ":"
               (zero-or-more " ")
               (group (one-or-more (any "0-9."))))
           line)
      (let ((value (string-to-number (match-string 1 line))))
        (setq text (concat text
                           (format "\n\nR-free: %.3f\n"
                                   value)
                           "Independent validation of refinement quality."))))
    (if (string-empty-p text)
        "\n\nStructure refinement statistics (REMARK 3)."
      text)))

(defun pdb--remark-geometry-extra (line)
  "Return geometry hover text for REMARK 500 LINE."
  (concat "\n\nGeometry checks: bond lengths/angles, stereochemistry, "
          "and close contacts."
          (if (string-match (rx "CLOSE" (one-or-more " ") "CONTACTS")
                            line)
              "\n\nClose contacts reported; atoms may be too close."
            "")))

(defun pdb--remark-hover-text (number line)
  "Return hover text for REMARK NUMBER on LINE, or nil."
  (let ((desc (cdr (assoc number pdb-remark-descriptions))))
    (when desc
      (concat (format "REMARK %d\n\n%s" number desc)
              (pcase number
                (465 (pdb--remark-missing-extra line))
                (2 (pdb--remark-resolution-extra line))
                (3 (pdb--remark-refinement-extra line))
                (500 (pdb--remark-geometry-extra line))
                (_ ""))))))

(defun pdb--remark-props (face)
  "Return FACE and hover properties for the matched REMARK line."
  (save-match-data
    (list 'face face 'help-echo (function pdb--help-echo))))

(defvar pdb-font-lock-keywords
  `((,(rx bol (group (any "A-Z") (zero-or-more (any "A-Z0-9"))))
     (1 (pdb--record-props)))
    (,(rx bol
          (group (or "ATOM  " "HETATM"))
          (group (repeat 5 nonl))
          nonl
          (group (repeat 4 nonl))
          (group nonl)
          (group (repeat 3 nonl))
          nonl
          (group nonl)
          (group (repeat 4 nonl))
          (group nonl)
          (repeat 3 nonl)
          (group (repeat 8 nonl))
          (group (repeat 8 nonl))
          (group (repeat 8 nonl))
          (optional (group (repeat 6 nonl)))
          (optional (group (repeat 6 nonl))))
      (2 (pdb--atom-field-props 2 'pdb-atom-index-face) nil t)
      (3 (pdb--atom-field-props 3 'pdb-atom-name-face) nil t)
      (4 (pdb--atom-field-props 4 'pdb-altloc-face) nil t)
      (5 (pdb--residue-props 5) nil t)
      (6 (pdb--atom-field-props 6 'pdb-chain-face) nil t)
      (7 (pdb--atom-field-props 7 'pdb-residue-number-face) nil t)
      (8 (pdb--atom-field-props 8 'pdb-icode-face) nil t)
      (9 (pdb--atom-field-props 9 'pdb-coordinate-face) nil t)
      (10 (pdb--atom-field-props 10 'pdb-coordinate-face) nil t)
      (11 (pdb--atom-field-props 11 'pdb-coordinate-face) nil t)
      (12 (pdb--atom-field-props 12 'pdb-occupancy-face) nil t)
      (13 (pdb--atom-field-props 13 'pdb-bfactor-face) nil t))
    (,(rx bol
          (group (or "ATOM  " "HETATM"))
          (repeat 66 nonl)
          (group (repeat 4 nonl))
          (group (repeat 2 nonl))
          (optional (group (repeat 2 nonl))))
      (2 (pdb--atom-field-props 2 'pdb-segment-face) nil t)
      (3 (pdb--atom-field-props 3 'pdb-element-face) nil t)
      (4 (pdb--atom-field-props 4 'pdb-charge-face) nil t))
    (,(rx bol
          (group "TER") "   "
          (group (repeat 5 nonl))
          (repeat 6 nonl)
          (group (repeat 3 nonl))
          nonl
          (group nonl)
          (group (repeat 4 nonl))
          (group nonl))
      (2 (pdb--atom-field-props 2 'pdb-atom-index-face)
         nil t)
      (3 (pdb--residue-props 3) nil t)
      (4 (pdb--atom-field-props 4 'pdb-chain-face) nil t)
      (5 (pdb--atom-field-props 5 'pdb-residue-number-face)
         nil t)
      (6 (pdb--atom-field-props 6 'pdb-icode-face) nil t))
    (,(rx bol (group (or "MODEL" "ENDMDL"))
          (zero-or-more " ")
          (group (one-or-more (any "0-9"))))
     (2 'pdb-model-number-face))
    (,(rx bol (group (or "HEADER" "TITLE " "COMPND" "SOURCE" "AUTHOR"))
          (group (zero-or-more nonl)))
     (2 'pdb-comment-face))
    (,(rx bol (group "REMARK")
          (one-or-more " ")
          (group (one-or-more (any "0-9")))
          (zero-or-more " ")
          (group (zero-or-more nonl)))
     (2 (pdb--remark-props 'pdb-remark-number-face) nil t)
     (3 (pdb--remark-props 'pdb-comment-face) nil t))
    (,(rx (group (optional (or "-" "+"))
                 (zero-or-more (any "0-9"))
                 (optional ".")
                 (one-or-more (any "0-9"))))
     (1 'pdb-number-face)))
  "Font-lock keywords for `pdb-mode'.")


(defconst pdb--record-templates
  (list
    (list "Header Record" "header" "PDB header record"
     (concat
      "HEADER    ${1:CLASSIFICATION}                     "
      "     ${2:20-MAY-93}   ${3:1HVJ}              "
     ))
    (list "Title Record" "title" "PDB title record"
     (concat
      "TITLE     ${1:TITLE OF THE EXPERIMENT}            "
      "                                   "
     ))
    (list "Compound Record" "compnd" "PDB compound record"
     (concat
      "COMPND    MOL_ID: ${1:1};                         "
      "                                   \nCOMPND   2 MO"
      "LECULE: ${2:MOLECULE NAME};                       "
      "                      \nCOMPND   3 CHAIN: ${3:A}; "
      "                                                  "
      "         \nCOMPND   4 SYNONYM: ${4:SYNONYM};      "
      "                                              "
     ))
    (list "Source Record" "source" "PDB source record"
     (concat
      "SOURCE    MOL_ID: ${1:1};                         "
      "                                   \nSOURCE   2 OR"
      "GANISM_SCIENTIFIC: ${2:ORGANISM NAME};            "
      "                      \nSOURCE   3 ORGANISM_TAXID:"
      " ${3:TAXID};                                      "
      "         "
     ))
    (list "Atom Record" "atom" "PDB atom record"
     (concat
      "ATOM      ${1:1}  ${2:N}   ${3:ALA} ${4:A}   ${5:1"
      "}      ${6:20.154}   ${7:1.615}  ${8:12.321}  ${9:"
      "1.00} ${10:11.91}           ${11:N}  "
     ))
    (list "HetAtom Record" "hetatm" "PDB hetatm record"
     (concat
      "HETATM  ${1:501}  ${2:O}   ${3:HOH} ${4:A}  ${5:77"
      "}      ${6:22.140}   ${7:2.615}  ${8:13.221}  ${9:"
      "1.00} ${10:10.00}           ${11:O}  "
     ))
    (list "Model Record" "model" "PDB model record with ENDMDL"
     (concat
      "MODEL        ${1:1}                               "
      "                                   \nENDMDL       "
      "                                                  "
      "                 "
     ))
    (list "Helix Record" "helix" "PDB helix record"
     (concat
      "HELIX    ${1:1}   ${2:1} ${3:GLY} ${4:A}   ${5:86}"
      "  ${6:GLY} ${7:A}   ${8:94}  ${9:1}               "
      "                    ${10:9}    "
     ))
    (list "Sheet Record" "sheet" "PDB sheet record"
     (concat
      "SHEET    ${1:1}   ${2:A} ${3:5} ${4:THR} ${5:A} ${"
      "6:107}  ${7:ARG} ${8:A} ${9:110}  ${10:0}         "
      "                               "
     ))
    (list "SSBOND Record" "ssbond" "PDB disulfide bond record"
     (concat
      "SSBOND   ${1:1} ${2:CYS} ${3:A}   ${4:65}    ${5:C"
      "YS} ${6:A}   ${7:72}                          ${8:"
      "1555}   ${9:1555}  ${10:2.03}  "
     ))
    (list "Crystal Record" "cryst1" "PDB crystal record"
     (concat
      "CRYST1   ${1:50.240}   ${2:58.150}   ${3:61.610}  "
      "${4:90.00}  ${5:90.00}  ${6:90.00} ${7:P 21 21 21}"
      "    ${8:4}          "
     ))
    (list "Connect Record" "conect" "PDB connectivity record"
     (concat
      "CONECT    ${1:1}    ${2:2}    ${3:5}              "
      "                                             "
     ))
    (list "TER Record" "ter" "PDB chain terminator record"
     (concat
      "TER     ${1:485}      ${2:GLY} ${3:A}  ${4:77}    "
      "                                                  "
     ))
    (list "END Record" "end" "PDB end record"
     (concat
      "END                                               "
      "                              "
     ))
    (list "Remark Record" "remark" "PDB remark record"
     (concat
      "REMARK   ${1:1} ${2:REFERENCE 1}                  "
      "                                        "
     )))
  "PDB record templates from the GROMACS Helper extension.")


(defun pdb--render-template (template)
  "Render TEMPLATE, replacing ${N:default} fields with their defaults.
Return (TEXT FIRST-FIELD-BEG FIRST-FIELD-END); bounds are offsets
into TEXT."
  (let ((start 0)
        (out "")
        (first-beg nil)
        (first-end nil))
    (while (string-match
            (rx "$" "{" (group (one-or-more (any "0-9"))) ":"
                (group (zero-or-more (not (any "}")))) "}")
            template start)
      (let ((default (match-string 2 template)))
        (setq out (concat out
                         (substring template start
                                    (match-beginning 0))))
        (when (null first-beg)
          (setq first-beg (length out)
                first-end (+ (length out) (length default))))
        (setq out (concat out default)
              start (match-end 0))))
    (list (concat out (substring template start)) first-beg first-end)))

(defun pdb--template-entry (key)
  "Return the PDB template entry matching name or prefix KEY."
  (let (found)
    (dolist (entry pdb--record-templates)
      (when (or (equal (nth 0 entry) key)
                (equal (nth 1 entry) key))
        (setq found entry)))
    (unless found
      (user-error "Unknown PDB template: %s" key))
    found))

(defun pdb--template-label (entry)
  "Return the completing-read label for template ENTRY."
  (format "%-10s %s" (nth 1 entry) (nth 2 entry)))

(defun pdb--read-template-name ()
  "Read a PDB template prefix using minibuffer completion."
  (let* ((entries pdb--record-templates)
         (candidates (mapcar #'pdb--template-label entries))
         (choice (completing-read "PDB template: " candidates))
         (prefix nil))
    (dolist (entry entries)
      (when (equal (pdb--template-label entry) choice)
        (setq prefix (nth 1 entry))))
    (or prefix (user-error "Unknown PDB template: %s" choice))))

(defun pdb-insert-template (&optional template)
  "Insert a PDB record TEMPLATE and select its first editable field.
TEMPLATE may be a template name or prefix from `pdb--record-templates'."
  (interactive (list (pdb--read-template-name)))
  (let* ((entry (pdb--template-entry template))
         (body (nth 3 entry))
         (rendered (pdb--render-template body))
         (text (nth 0 rendered))
         (first-beg (nth 1 rendered))
         (first-end (nth 2 rendered)))
    (unless (bolp)
      (insert "\n"))
    (let ((base (point)))
      (insert text)
      (if first-beg
          (progn
            (goto-char (+ base first-beg))
            (when first-end
              (set-mark (+ base first-end))
              (activate-mark)))
        (goto-char (+ base (length text))))
      (message "Inserted PDB template: %s" (nth 1 entry)))))


(defconst pdb--residue-color-alist
  '(("residue_acidic" . pdb-residue-acidic-face)
    ("residue_basic" . pdb-residue-basic-face)
    ("residue_polar" . pdb-residue-polar-face)
    ("residue_nonpolar" . pdb-residue-nonpolar-face)
    ("residue_aromatic" . pdb-residue-aromatic-face)
    ("residue_special" . pdb-residue-special-face)
    ("residue_nucleotide" . pdb-residue-nucleotide-face)
    ("residue_ion" . pdb-residue-ion-face)
    ("residue_water" . pdb-residue-water-face)
    ("residue_other" . pdb-residue-other-face))
  "Residue names and faces available for color customization.")

(defconst pdb--field-color-alist
  '(("atom_name" . pdb-atom-name-face)
    ("atom_index" . pdb-atom-index-face)
    ("coordinate" . pdb-coordinate-face)
    ("chain_id" . pdb-chain-face)
    ("comment" . pdb-comment-face)
    ("number" . pdb-number-face)
    ("keyword" . pdb-record-face))
  "PDB field names and faces available for color customization.")

(defconst pdb--bold-face-alist
  (append pdb--residue-color-alist
          '(("atom_name" . pdb-atom-name-face)
            ("atom_index" . pdb-atom-index-face)
            ("coordinate" . pdb-coordinate-face)
            ("chain_id" . pdb-chain-face)))
  "Faces whose bold weight can be customized.")

(defconst pdb--all-pdb-faces
  '(pdb-key1-face
    pdb-comment-face
    pdb-record-face
    pdb-header-face
    pdb-primary-face
    pdb-heterogen-face
    pdb-secondary-face
    pdb-connectivity-annotation-face
    pdb-crystallographic-face
    pdb-coordinate-record-face
    pdb-connectivity-face
    pdb-bookkeeping-face
    pdb-model-number-face
    pdb-number-face
    pdb-remark-number-face
    pdb-atom-index-face
    pdb-atom-name-face
    pdb-altloc-face
    pdb-chain-face
    pdb-residue-number-face
    pdb-icode-face
    pdb-coordinate-face
    pdb-occupancy-face
    pdb-bfactor-face
    pdb-segment-face
    pdb-element-face
    pdb-charge-face
    pdb-residue-acidic-face
    pdb-residue-basic-face
    pdb-residue-polar-face
    pdb-residue-nonpolar-face
    pdb-residue-aromatic-face
    pdb-residue-special-face
    pdb-residue-nucleotide-face
    pdb-residue-ion-face
    pdb-residue-water-face
    pdb-residue-other-face)
  "All faces defined by `pdb-mode'.")

(defun pdb--read-color (label)
  "Read a valid color with prompt LABEL."
  (let ((color (read-color (format "Color for %s (hex or name): " label))))
    (unless (color-defined-p color)
      (user-error "Invalid color: %s" color))
    color))

(defun pdb--set-face-color (face color)
  "Set FACE foreground to COLOR."
  (set-face-attribute face nil :foreground color)
  (message "Updated %s color to %s" face color))

(defun pdb--face-color-entry (alist name)
  "Return the face entry for NAME in ALIST or signal a user error."
  (or (cdr (assoc name alist))
      (user-error "Unknown name: %s" name)))

(defun pdb-configure-residue-colors ()
  "Choose a residue type and set its foreground color.
The color may be a hex string such as #d2e7dc or an Emacs color name."
  (interactive)
  (let* ((name (completing-read
                "Residue type: "
                (mapcar #'car pdb--residue-color-alist)))
         (face (pdb--face-color-entry pdb--residue-color-alist name))
         (color (pdb--read-color name)))
    (pdb--set-face-color face color)))

(defun pdb-configure-field-colors ()
  "Choose an atom-field category and set its foreground color."
  (interactive)
  (let* ((name (completing-read
                "PDB field: "
                (mapcar #'car pdb--field-color-alist)))
         (face (pdb--face-color-entry pdb--field-color-alist name))
         (color (pdb--read-color name)))
    (pdb--set-face-color face color)))

(defun pdb--set-face-bold (face bold)
  "Set FACE weight to bold when BOLD is non-nil, else normal."
  (set-face-attribute face nil :weight (if bold 'bold 'normal))
  (message "%s is now %s" face (if bold "bold" "normal")))

(defun pdb-toggle-face-bold ()
  "Choose a configurable face and toggle its bold weight."
  (interactive)
  (let* ((name (completing-read
                "Face: "
                (mapcar #'car pdb--bold-face-alist)))
         (face (pdb--face-color-entry pdb--bold-face-alist name))
         (current (face-attribute face :weight nil t))
         (bold (not (eq current 'bold))))
    (unless (memq current '(bold normal))
      (setq bold t))
    (pdb--set-face-bold face bold)))

(defun pdb--reset-pdb-faces ()
  "Recalculate all PDB faces from their default face specs."
  (dolist (face pdb--all-pdb-faces)
    (face-spec-recalc face (selected-frame))))

(defun pdb-reset-colors ()
  "Reset all PDB face colors and weights to their defaults."
  (interactive)
  (when (y-or-n-p "Reset all PDB faces to defaults? ")
    (pdb--reset-pdb-faces)
    (message "PDB faces reset to defaults")))

(defun pdb-toggle-highlighting ()
  "Toggle font-lock highlighting in the current PDB buffer."
  (interactive)
  (font-lock-mode (if font-lock-mode 0 1))
  (message "PDB highlighting %s"
           (if font-lock-mode "enabled" "disabled")))

(defun pdb--syntax-propertize (start end)
  "Mark REMARK record lines as comments between START and END."
  (save-excursion
    (goto-char (max (point-min) start))
    (beginning-of-line)
    (while (and (< (point) end) (not (eobp)))
      (when (looking-at (rx bol (group "R") "EMARK"))
        (put-text-property
         (match-beginning 1) (match-end 1)
         'syntax-table (string-to-syntax "<")))
      (forward-line 1))))

(defun pdb--folding-ranges ()
  "Return foldable ranges as (START . END) 1-based line numbers."
  (let* ((lines (pdb--buffer-lines))
         (n (length lines))
         (i 0)
         (ranges nil))
    (while (< i n)
      (let ((record (pdb--line-record (aref lines i))))
        (cond
         ((member record pdb-header-record-names)
          (let ((j (1+ i)))
            (while (and (< j n)
                        (member (pdb--line-record (aref lines j))
                                pdb-header-record-names))
              (setq j (1+ j)))
            (when (> (- j i) 1)
              (push (cons (1+ i) j) ranges))
            (setq i j)))
         ((equal record "REMARK")
          (let ((j (1+ i)))
            (while (and (< j n)
                        (equal (pdb--line-record (aref lines j)) "REMARK"))
              (setq j (1+ j)))
            (when (> (- j i) 1)
              (push (cons (1+ i) j) ranges))
            (setq i j)))
         ((equal record "MODEL")
          (let ((j (1+ i))
                (end nil))
            (while (and (< j n) (not end))
              (when (equal (pdb--line-record (aref lines j)) "ENDMDL")
                (setq end j))
              (setq j (1+ j)))
            (when end
              (push (cons (1+ i) (1+ end)) ranges)))
          (setq i (1+ i)))
         ((member record '("ATOM" "HETATM"))
          (let* ((line (aref lines i))
                 (chain (string-trim (pdb--line-columns line 21 22)))
                 (chain (if (string-empty-p chain) "Unknown" chain))
                 (j (1+ i))
                 (done nil))
            (while (and (< j n) (not done))
              (let* ((next (aref lines j))
                     (rec (pdb--line-record next)))
                (cond
                 ((equal rec "TER")
                  (setq j (1+ j)
                        done t))
                 ((and (member rec '("ATOM" "HETATM"))
                       (equal
                        (let ((c (string-trim
                                  (pdb--line-columns next 21 22))))
                          (if (string-empty-p c) "Unknown" c))
                        chain))
                  (setq j (1+ j)))
                 (t (setq done t)))))
            (when (> (- j i) 1)
              (push (cons (1+ i) j) ranges))
            (setq i j)))
         ((member record '("TER" "ENDMDL"))
          (setq i (1+ i)))
         ((equal record "CONECT")
          (let ((j (1+ i)))
            (while (and (< j n)
                        (equal (pdb--line-record (aref lines j)) "CONECT"))
              (setq j (1+ j)))
            (when (> (- j i) 1)
              (push (cons (1+ i) j) ranges))
            (setq i j)))
         ((string-empty-p record)
          (setq i (1+ i)))
         (t
          (let ((j (1+ i)))
            (while (and (< j n)
                        (equal (pdb--line-record (aref lines j)) record))
              (setq j (1+ j)))
            (when (> (- j i) 1)
              (push (cons (1+ i) j) ranges))
            (setq i j))))))
    (nreverse ranges)))

(defun pdb--innermost-range-at-line (ranges line)
  "Return the innermost of RANGES containing 1-based LINE."
  (let (best)
    (dolist (range ranges best)
      (when (and (<= (car range) line)
                 (<= line (cdr range)))
        (when (or (null best) (> (car range) (car best)))
          (setq best range))))))

(defun pdb--fold-overlay-for-range (range)
  "Return the fold overlay covering RANGE, if present."
  (let ((beg (save-excursion (goto-char (point-min))
                                  (line-beginning-position (car range))))
        (end (save-excursion (goto-char (point-min))
                                 (line-end-position (cdr range))))
        (result nil))
    (dolist (ov (overlays-in beg (min (point-max) (1+ end))))
      (when (and (eq (overlay-get ov 'pdb-fold) t)
                 (equal (overlay-get ov 'pdb-fold-range) range))
        (setq result ov)))
    result))

(defun pdb--make-fold-overlay (range)
  "Create and return a fold overlay hiding RANGE."
  (let* ((start (car range))
         (end (cdr range))
         (beg (save-excursion (goto-char (point-min))
                            (line-end-position start)))
         (end-pos (min (point-max) (1+ (save-excursion (goto-char (point-min))
                          (line-end-position end)))))
         (ov (make-overlay beg end-pos nil nil)))
    (overlay-put ov 'pdb-fold t)
    (overlay-put ov 'pdb-fold-range range)
    (overlay-put ov 'invisible t)
    (overlay-put ov 'before-string " ...")
    ov))

(defun pdb-fold-toggle ()
  "Toggle folding of the PDB section at point."
  (interactive)
  (let* ((line (line-number-at-pos (point)))
         (ranges (pdb--folding-ranges))
         (range (pdb--innermost-range-at-line ranges line)))
    (if (null range)
        (message "No foldable PDB section at point")
      (let ((ov (pdb--fold-overlay-for-range range)))
        (if ov
            (progn
              (delete-overlay ov)
              (message "Unfolded PDB section"))
          (pdb--make-fold-overlay range)
          (message "Folded PDB section"))))))

(defun pdb-fold-all ()
  "Fold all detected PDB sections in the current buffer."
  (interactive)
  (pdb-unfold-all)
  (dolist (range (pdb--folding-ranges))
    (pdb--make-fold-overlay range))
  (message "Folded PDB sections"))

(defun pdb-unfold-all ()
  "Remove all PDB folding overlays from the current buffer."
  (interactive)
  (dolist (ov (overlays-in (point-min) (point-max)))
    (when (overlay-get ov 'pdb-fold)
      (delete-overlay ov)))
  (message "Unfolded all PDB sections"))

(defun pdb--imenu-reverse-tree (entries)
  "Reverse child lists in nested Imenu ENTRIES."
  (mapcar
   (lambda (entry)
     (if (and (consp entry)
              (consp (cdr entry))
              (listp (cdr entry)))
         (cons (car entry)
               (pdb--imenu-reverse-tree (cdr entry)))
       entry))
   (nreverse entries)))

(defun pdb--imenu-index ()
  "Return a hierarchical Imenu index for the current PDB buffer.
The tree maps Model -> Chain -> Residue -> Atom, with Header, Helix,
and Sheet entries at the top level."
  (save-excursion
    (goto-char (point-min))
    (let ((entries nil)
          (current-model nil)
          (current-chain nil)
          (current-chain-id nil)
          (current-residue nil)
          (last-residue-key nil))
      (while (not (eobp))
        (let* ((bol (line-beginning-position))
               (eol (line-end-position))
               (line (buffer-substring-no-properties bol eol))
               (record (pdb--line-record line))
               (pos bol))
          (cond
           ((equal record "HEADER")
            (let ((desc (string-trim
                         (pdb--line-columns line 6 (length line)))))
              (push (cons (if (string-empty-p desc)
                              "Header"
                            (concat "Header: " desc))
                          pos)
                    entries)))
           ((equal record "MODEL")
            (let* ((num (string-trim
                         (pdb--line-columns line 10 14)))
                   (name (format "Model %s"
                                 (if (string-empty-p num) "?" num)))
                   (model-entry (cons name nil)))
              (push model-entry entries)
              (setq current-model model-entry
                    current-chain nil
                    current-chain-id nil
                    current-residue nil
                    last-residue-key nil)))
           ((equal record "ENDMDL")
            (setq current-model nil
                  current-chain nil
                  current-chain-id nil
                  current-residue nil
                  last-residue-key nil))
           ((equal record "HELIX")
            (let ((id (string-trim
                       (pdb--line-columns line 7 10))))
              (push (cons (concat "Helix " id) pos) entries)))
           ((equal record "SHEET")
            (let ((strand (string-trim
                           (pdb--line-columns line 7 10)))
                  (sheet (string-trim
                          (pdb--line-columns line 11 14))))
              (push (cons (format "Sheet %s Strand %s" sheet strand)
                          pos)
                    entries)))
           ((member record '("ATOM" "HETATM"))
            (let* ((chain-id (string-trim
                              (pdb--line-columns line 21 22)))
                   (chain-name (if (string-empty-p chain-id)
                                   "Unknown"
                                 chain-id))
                   (res-name (string-trim
                              (pdb--line-columns line 17 20)))
                   (res-seq (string-trim
                             (pdb--line-columns line 22 26)))
                   (atom-name (string-trim
                               (pdb--line-columns line 12 16)))
                   (residue-key (concat res-name " " res-seq)))
              (when (or (null current-chain)
                        (not (equal chain-id current-chain-id)))
                (let ((chain-entry
                       (cons (concat "Chain " chain-name) nil)))
                  (if current-model
                      (setcdr current-model
                              (cons chain-entry (cdr current-model)))
                    (push chain-entry entries))
                  (setq current-chain chain-entry
                        current-chain-id chain-id
                        current-residue nil
                        last-residue-key nil)))
              (when (not (equal residue-key last-residue-key))
                (let ((residue-entry (cons residue-key nil)))
                  (setcdr current-chain
                          (cons residue-entry (cdr current-chain)))
                  (setq current-residue residue-entry
                        last-residue-key residue-key)))
              (setcdr current-residue
                      (cons (cons (if (string-empty-p atom-name)
                                      "Atom"
                                    atom-name)
                                  pos)
                            (cdr current-residue))))))
          (forward-line 1)))
      (pdb--imenu-reverse-tree entries))))

(defun pdb--collect-diagnostics ()
  "Return PDB validation issues as (LINE MESSAGE SEVERITY CODE) lists."
  (let* ((lines (pdb--buffer-lines))
         (n (length lines))
         (issues nil)
         (has-header nil)
         (has-end nil)
         (model-count 0)
         (endmdl-count 0)
         (chains nil)
         (r-factor nil)
         (i 0)
         (case-fold-search t))
    (while (< i n)
      (let* ((text (aref lines i))
             (record (pdb--line-record text))
             (line-no (1+ i)))
        (when (and (member record '("ATOM" "HETATM"))
                   (< (length text) 54))
          (push (list line-no
                      (concat "ATOM/HETATM record is too short; minimum "
                              "54 characters required.")
                      'error "short-atom-record")
                issues))
        (cond
         ((equal record "HEADER")
          (setq has-header t))
         ((equal record "END")
          (setq has-end t))
         ((equal record "MODEL")
          (setq model-count (1+ model-count)))
         ((equal record "ENDMDL")
          (setq endmdl-count (1+ endmdl-count)))
         ((equal record "TER")
          (let ((chain (string-trim
                        (pdb--line-columns text 21 22))))
            (when (and (not (string-empty-p chain))
                       (not (member chain chains)))
              (push chain chains))))
         ((equal record "REMARK")
          (let (matched)
            (dolist (pattern pdb-missing-residue-patterns)
              (when (string-match-p pattern text)
                (setq matched t)))
            (when matched
              (push (list line-no
                          (concat "File contains REMARK 465 missing-residue "
                                  "information; MD simulation may be affected.")
                          'warning "missing-residues")
                    issues)
              (let ((j (1+ i))
                    (limit (min n (+ i 20))))
                (while (and (< j limit)
                            (string-prefix-p "REMARK 465"
                                             (aref lines j)))
                  (let ((detail (aref lines j)))
                    (when (string-match
                           pdb-missing-residue-detail-regexp detail)
                      (push (list (1+ j)
                                  (format
                                   "Missing residue detail: %s-%s in chain %s."
                                   (match-string 1 detail)
                                   (match-string 3 detail)
                                   (match-string 2 detail))
                                  'note "missing-residue-detail")
                            issues)))
                  (setq j (1+ j)))))
            (when (string-match pdb-missing-residue-detail-regexp text)
              (push (list line-no
                          (format "Missing residue: %s %s (chain %s)."
                                  (match-string 1 text)
                                  (match-string 3 text)
                                  (match-string 2 text))
                          'error "specific-missing-residue")
                    issues))
            (dolist (item pdb-structural-remark-patterns)
              (when (string-match-p (car item) text)
                (push (list line-no
                            (concat "Structure quality issue: "
                                    (cdr item) ".")
                            'note "structural-issue")
                      issues)))
            (when (string-match
                   (rx "REMARK" (one-or-more " ") "2" (one-or-more " ")
                       "RESOLUTION" "." (zero-or-more " ")
                       (group (one-or-more (any "0-9.")))
                       (zero-or-more " ") "ANGSTROMS")
                   text)
              (let* ((value (string-to-number (match-string 1 text)))
                     (message
                      (format "Experimental resolution: %.2f A." value))
                     (severity 'note))
                (cond ((> value 3.0)
                       (setq severity 'warning)
                       (setq message
                             (concat message
                                     " Low resolution; verify structure.")))
                      ((<= value 1.5)
                       (setq message
                             (concat message " High resolution."))))
                (push (list line-no message severity "resolution-info")
                      issues)))
            (when (string-match
                   (rx "REMARK" (one-or-more " ") "3"
                       (one-or-more " ") "R" (one-or-more " ")
                       "VALUE" (one-or-more " ") "(WORKING SET)"
                       (zero-or-more " ") ":" (zero-or-more " ")
                       (group (one-or-more (any "0-9."))))
                   text)
              (let* ((value (string-to-number (match-string 1 text)))
                     (message (format "R-factor: %.3f." value))
                     (severity 'note))
                (when (> value 0.25)
                  (setq severity 'warning)
                  (setq message
                        (concat message
                                " High R-factor; accuracy may suffer.")))
                (setq r-factor value)
                (push (list line-no message severity "r-factor-info")
                      issues)))
            (when (string-match
                   (rx "REMARK" (one-or-more " ") "3"
                       (one-or-more " ") "R" (one-or-more " ")
                       "VALUE" (one-or-more " ") "(FREE)"
                       (zero-or-more " ") ":" (zero-or-more " ")
                       (group (one-or-more (any "0-9."))))
                   text)
              (let* ((value (string-to-number (match-string 1 text)))
                     (message (format "R-free: %.3f." value)))
                (when (and r-factor
                           (> (- value r-factor) 0.1))
                  (setq message
                        (concat message
                                " R-free differs from R-factor by > 0.1; "
                                "possible overfitting.")))
                (push (list line-no message 'note "r-free-info")
                      issues))))))
        (setq i (1+ i))))
    (unless has-header
      (push (list 1 "PDB file should start with a HEADER record."
                  'note "missing-header")
            issues))
    (unless has-end
      (push (list (max 1 n) "PDB file should end with an END record."
                  'warning "missing-end")
            issues))
    (when (/= model-count endmdl-count)
      (push (list 1
                  (format "Mismatched MODEL (%d) and ENDMDL (%d) records."
                          model-count endmdl-count)
                  'error "model-mismatch")
            issues))
    (when chains
      (push (list 1
                  (format "TER records terminate chains: %s."
                          (mapconcat #'identity (nreverse chains) ", "))
                  'note "chain-breaks")
            issues))
    (sort (nreverse issues)
          (lambda (a b) (< (car a) (car b))))))

(defun pdb--line-region (line)
  "Return buffer positions (BEG . END) for 1-based LINE."
  (save-excursion
    (goto-char (point-min))
    (let ((beg (line-beginning-position line))
          (end (line-end-position line)))
      (when (= beg end)
        (setq end (min (point-max) (1+ end))))
      (cons beg (max beg end)))))

(declare-function flymake-mode "flymake")
(declare-function flymake-make-diagnostic "flymake")

(put 'pdb--flymake-backend 'flymake-always-safe t)

(defun pdb--flymake-backend (report-fn &rest _args)
  "Report PDB validation diagnostics through Flymake."
  (let ((diagnostics nil))
    (dolist (issue (pdb--collect-diagnostics))
      (let ((region (pdb--line-region (nth 0 issue))))
        (push (flymake-make-diagnostic
               (current-buffer)
               (car region) (cdr region)
               (pcase (nth 2 issue)
                 ('error :error)
                 ('warning :warning)
                 (_ :note))
               (list "pdb" (nth 3 issue) (nth 1 issue)))
              diagnostics)))
    (funcall report-fn (nreverse diagnostics))))

(defun pdb-validate-file ()
  "Validate the current PDB buffer and display the diagnostics."
  (interactive)
  (let ((issues (pdb--collect-diagnostics))
        (buf (get-buffer-create "*PDB validation*")))
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (erase-buffer)
        (special-mode)
        (insert (format "PDB validation: %d issue(s)\n\n"
                        (length issues)))
        (if (null issues)
            (insert "No issues found.\n")
          (dolist (issue issues)
            (insert
             (format "%d: [%s] %s (%s)\n"
                     (nth 0 issue)
                     (upcase (symbol-name (nth 2 issue)))
                     (nth 1 issue)
                     (nth 3 issue)))))))
    (message "PDB validation: %d issue(s)" (length issues))
    (display-buffer buf)))


(defun pdb--http-status-line ()
  "Return the HTTP status line at the start of the current buffer."
  (save-excursion
    (goto-char (point-min))
    (string-trim (buffer-substring (point) (line-end-position)))))

(defun pdb--http-response-ok-p ()
  "Return non-nil if the current buffer starts with an HTTP 2xx status."
  (string-match-p
   (rx bol "HTTP/" (one-or-more (any "0-9.")) " " "2"
       (repeat 2 (any "0-9")))
   (pdb--http-status-line)))

(defun pdb--activate-region ()
  (when (marker-position (mark-marker))
    (exchange-point-and-mark)
    (exchange-point-and-mark)))


(defun pdb-sub-selectlocal (pdb-test-string)
  "Select current chain/residue"
  ;; elisp has no not (regexp) search, so this is complicated
  (beginning-of-line)
  ;; go back to closest non-matching residue
  (while (progn
	       (re-search-backward pdb--re-bol-nonl nil t)
	       (cond ((= (point) (point-min))
		          (goto-char (line-beginning-position))
		          (setq pdb-start-user-region (line-beginning-position))
		          nil)
		         ((not (looking-at
			            (concat pdb--re-atom-hetatm-anisou
				                pdb-test-string)))
		          (setq pdb-start-user-region (+ (line-end-position) 1))
		          nil)
		         (t))))
  (goto-char pdb-start-user-region)
  ;; find next non-matching residue
  (while
      (progn
	    (re-search-forward
         pdb--re-atom-hetatm-anisou (point-max) 1 nil)
	    (cond
          ((not (looking-at pdb-test-string))
		   (progn
		     ;; roll back to previous matching residue
		     (goto-char (- (line-beginning-position) 1 ))
		     (re-search-backward
              pdb--re-atom-hetatm-anisou nil (point) nil)
		     (goto-char (+ 1 (line-end-position))))
		   nil)
		  (t))))
  (setq pdb-end-user-region (line-beginning-position))
  ;; mark out region
  (set-mark pdb-start-user-region)
  (goto-char pdb-end-user-region)
  (pdb--activate-region))


;; Individual Functions:
;; SELECT...
(defun pdb-select-chain  (pdb-test-string)
  "Select current chain\n"
  (interactive "sWhich chain ?(1 char. RET signifies current chain): ")
  (if (= 0 (length pdb-test-string))
      (progn
        (goto-char (line-beginning-position))
        (re-search-forward pdb--re-atom-hetatm-anisou nil t)
        (setq pdb-test-string
              (buffer-substring (+ (line-beginning-position) 21)
                                (+ (line-beginning-position) 22)))))
  (pdb-sub-selectlocal
   (concat (rx (repeat 15 nonl))
           (regexp-quote pdb-test-string))))

(defun pdb-select-residue  ( )
  "Select current residue"
  (interactive "")
  (let ((str (concat (rx (repeat 11 nonl))
                     (regexp-quote
                      (buffer-substring
                       (+ (line-beginning-position) 17)
                       (+ (line-beginning-position) 26))))))
    (pdb-sub-selectlocal str)))

(defun pdb--parse-zone-endpoint (token)
  "Return (CHAIN . RESIDUE) parsed from TOKEN."
  (let ((regexp
         (rx bos
             (optional (group (any "A-Za-z")))
             (group (optional (or "-" "+"))
                    (one-or-more (any "0-9")))
             eos)))
    (unless (string-match regexp token)
      (user-error "ERROR[PDB]: Invalid zone endpoint %s" token))
    (cons (if (match-beginning 1)
              (upcase (match-string 1 token))
            " ")
          (string-to-number (match-string 2 token)))))

(defun pdb-select-zone  (pdb-test-string)
  "Select zone"
  (interactive "sEnter zone ([Chain][Res1] [Chain][Res2]): ")
  (let ((tokens (split-string (string-trim pdb-test-string)
                              (rx (one-or-more (any " \t")))
                              t)))
    (unless (= (length tokens) 2)
      (user-error "ERROR[PDB]: Zone needs two endpoints"))
    (let* ((start (pdb--parse-zone-endpoint (nth 0 tokens)))
           (end (pdb--parse-zone-endpoint (nth 1 tokens)))
           (start-chain (car start))
           (start-number (cdr start))
           (end-chain (car end))
           (end-number (cdr end))
           (str (rx-to-string
                 `(seq bol (or "ATOM  " "HETATM")
                       (repeat 15 nonl)
                       ,start-chain
                       ,(format "%4d" start-number)))))
      (goto-char (point-min))
      (unless (re-search-forward str nil t)
        (user-error "ERROR[PDB]: Start of zone not found"))
      (setq pdb-start-user-region (line-beginning-position))
      (setq str (rx-to-string
                 `(seq bol (or "ATOM  " "HETATM")
                       (repeat 15 nonl)
                       ,end-chain
                       ,(format "%4d" end-number))))
      (goto-char (point-max))
      (unless (re-search-backward str nil t)
        (user-error "ERROR[PDB]: End of zone not found"))
      (setq pdb-end-user-region
            (min (1+ (line-end-position)) (point-max)))
      (pdb-sub-markregion))))

;; NAVIGATE
(defun pdb-forward-residue  ( )
  "Jump to start of next residue"
  (interactive "")
  (let ((str (rx-to-string
              `(seq (repeat 5 nonl) " " (repeat 5 nonl)
                    ,(buffer-substring
                      (+ (line-beginning-position) 17)
                      (+ (line-beginning-position) 26))))))
    (re-search-forward pdb--re-atom-hetatm nil t)
    (goto-char (line-beginning-position))
    ;; elisp has no not (regexp) search, so this is complicated
    (while (progn
	         (re-search-forward pdb--re-atom-hetatm
                                (point-max) (point) nil)
	         (cond ((not (looking-at str))
		            (progn
		              (goto-char  (line-beginning-position)))
		            nil)
		           (t)))))
  (goto-char (line-beginning-position))
  (pdb--activate-region))

(defun pdb-forward-chain  ( )
  "Jump to start of next chain"
  (interactive "")
  (let ((str (rx-to-string
              `(seq (repeat 15 nonl)
                    ,(buffer-substring
                      (+ (line-beginning-position) 21)
                      (+ (line-beginning-position) 22))))))
    (re-search-forward pdb--re-atom-hetatm nil t)
    (goto-char (line-beginning-position))
    (while (progn
	         (re-search-forward pdb--re-atom-hetatm
                                (point-max) (point) nil)
	         (cond ((not (looking-at str))
		            (progn
		              ;; roll back to previous matching residue
		              (goto-char  (line-beginning-position)))
		            nil)
		           (t)))))
  (setq pdb-end-user-region (line-beginning-position))
  ;; mark out region
  (goto-char pdb-end-user-region)
  (pdb--activate-region))

(defun pdb-back-residue  ( )
  "Jump to start of current/previous residue."
  (interactive "")
  (re-search-backward pdb--re-atom-hetatm nil t )
  (let ((str (rx-to-string
              `(seq (repeat 17 nonl)
                    ,(buffer-substring
                      (+ (line-beginning-position) 17)
                      (+ (line-beginning-position) 26))))))
    (while (and
	        (re-search-backward pdb--re-atom-hetatm nil t)
	        (looking-at str)))
    (when (not (looking-at str))
      (re-search-forward pdb--re-atom-hetatm nil t 2)))
  (setq pdb-end-user-region (line-beginning-position))
  (goto-char pdb-end-user-region)
  (pdb--activate-region))

(defun pdb-back-chain  ( )
  "Jump to start of current/previous chain."
  (interactive "")
  (re-search-backward pdb--re-atom-hetatm nil t )
  (let ((str (rx-to-string
              `(seq (repeat 21 nonl)
                    ,(buffer-substring
                      (+ (line-beginning-position) 21)
                      (+ (line-beginning-position) 22))))))
    (while (and
	        (re-search-backward pdb--re-atom-hetatm nil t )
	        (looking-at str)))
    (when (not (looking-at str))
      (re-search-forward pdb--re-atom-hetatm nil t 2)))
  (setq pdb-end-user-region (line-beginning-position))
  (goto-char pdb-end-user-region)
  (pdb--activate-region))

;; CHANGE VALUES
(defun pdb-change-bfactor (b e pdb-test-number)
  "Change selected B-factors to requested value."
  (interactive "r\nnRequested B-factor (max 999.99): ")
  (if (> pdb-test-number 999.99) (error "ERROR[PDB]: Number too big"))
  (if (< pdb-test-number 0)
      (setq pdb-test-number 20))
  (setq pdb-test-number (format "%6.2f" pdb-test-number))
  (pdb-sub-defineregion b e)
  (pdb-sub-change pdb-test-number 60 6)
  (pdb-sub-markregion))

(defun pdb-change-occu (b e pdb-test-number)
  "Change occupancy to requested value."
  (interactive "r\nnRequested occupancy: ")
  (if (> pdb-test-number 99.99) (error "ERROR[PDB]: Number too big"))
  (if (> pdb-test-number 1)
      (message "WARNING: Occupancy greater than 1.00"))
  (if (< pdb-test-number 0)
      (setq pdb-test-number 0.0))
  (setq pdb-test-number (format "%5.2f" pdb-test-number))
  (pdb-sub-defineregion b e)
  (pdb-sub-change pdb-test-number 55 5)
  (pdb-sub-markregion))

(defun pdb-change-alternate (b e pdb-test-string)
  "Change alternate conformation ID of selected atoms."
  (interactive "r \ns:Alternate ID: ")
  (if (= (length pdb-test-string) 0)
      (error "ERROR[PDB]: One character please - try again"))
  (setq pdb-test-string (upcase  (substring pdb-test-string 0 1)))
  (pdb-sub-defineregion b e)
  (pdb-sub-change pdb-test-string 16 1)
  (pdb-sub-markregion))

(defun pdb-change-chain (b e pdb-test-string)
  "Change chain ID of selected atoms."
  (interactive "r \nsChain ID: ")
  (if (= (length pdb-test-string) 0)
      (error "ERROR[PDB]: One character please - try again"))
  (setq pdb-test-string (upcase  (substring pdb-test-string 0 1)))
  (pdb-sub-defineregion b e)
  (pdb-sub-change pdb-test-string 21 1)
  (pdb-sub-markregion))

(defun pdb-change-name (b e pdb-test-string)
  "Change selected atom names."
  (interactive "r \nsAtom Name (4 chars, space first if not metal): ")
  (if (/= (length pdb-test-string) 4)
      (error "ERROR[PDB]: 4 characters please. Space first if not a metal"))
  (setq pdb-test-string (upcase pdb-test-string))
  (pdb-sub-defineregion b e)
  (pdb-sub-change pdb-test-string 12 4)
  (pdb-sub-markregion))

(defun pdb-change-residue (b e pdb-test-number)
  "Change residue number to given value."
  (interactive "r \nnNew residue number:")
  (setq pdb-test-number (format "%4d" pdb-test-number))
  (pdb-sub-defineregion b e )
  (pdb-sub-change pdb-test-number 22 4)
  (pdb-sub-markregion))

(defun pdb-change-segid (b e pdb-test-string)
  "Add SEGID to selected atoms."
  (interactive "r \nsSEGID: ")
  (when ( = (length pdb-test-string) 0)
    (setq pdb-test-string
          (buffer-substring
           (+ (line-beginning-position) 21)
           (+ (line-beginning-position) 22))))
  (setq pdb-test-string (upcase pdb-test-string))
  (setq pdb-test-string (format "%-4s" pdb-test-string))
  (pdb-sub-defineregion b e )
  (pdb-sub-change pdb-test-string 72 4)
  (pdb-sub-markregion))

(defun pdb-change-type (b e pdb-test-string)
  "Change residue type of selected atoms."
  (interactive "r \nsNew Residue type: ")
  (if (< (length pdb-test-string) 3)
      (error "ERROR[PDB]: Three characters please - try again"))
  (setq pdb-test-string (upcase  (substring pdb-test-string 0 3)))
  (pdb-sub-defineregion b e)
  (pdb-sub-change pdb-test-string 17 3)
  (pdb-sub-markregion))

;; INCREMENT VALUES
(defun pdb-increment-bfactor (b e pdb-test-string)
  "Increment B-factor by given value."
  (interactive "r \nsNumber to add to B-factor: ")
  (pdb-sub-defineregion b e)
  (while (< (point) pdb-end-user-region)
    (re-search-forward pdb--re-atom-hetatm-nospace
                       pdb-end-user-region 1 nil)
    (cond ((< (point) pdb-end-user-region)
	       (pdb-sub-pad)
	       (let ((str (buffer-substring
                       (+ (line-beginning-position) 60)
                       (+ (line-beginning-position) 66))))
	         (setq str (+ (eval (string-to-number str))
                          (eval (string-to-number pdb-test-string))))
	         (pdb-sub-change2 (format "%6.2f" str) 60 6)))))
  (pdb-sub-markregion))

(defun pdb-scale-bfactor (b e pdb-test-string)
  "Scale B-factor by given value."
  (interactive "r \nsNumber to scale B-factor by: ")
  (pdb-sub-defineregion b e)
  (while (< (point) pdb-end-user-region)
    (re-search-forward pdb--re-atom-hetatm-nospace
                       pdb-end-user-region 1 nil)
    (cond ((< (point) pdb-end-user-region)
	       (pdb-sub-pad)
	       (let ((str (buffer-substring
                       (+ (line-beginning-position) 60)
                       (+ (line-beginning-position) 66))))
	         (setq str (* (eval (string-to-number str))
                          (eval (string-to-number pdb-test-string))))
	         (pdb-sub-change2 (format "%6.2f" str) 60 6)))))
  (pdb-sub-markregion))

(defun pdb-increment-residue (b e pdb-test-string)
  "Increment residue number by given value."
  (interactive "r \nsNumber to increase residue number by: ")
  (pdb-sub-defineregion b e)
  (while (< (point) pdb-end-user-region)
    (re-search-forward pdb--re-atom-hetatm-anisou-ter
                       pdb-end-user-region 1 nil)
    (cond ((< (point) pdb-end-user-region)
	       (pdb-sub-pad)
	       (let ((str (buffer-substring
                       (+ (line-beginning-position) 22)
                       (+ (line-beginning-position) 26))))
	         (let ((str (+ (eval (string-to-number str))
                           (eval (string-to-number pdb-test-string)))))
	           (pdb-sub-change2 (format "%4d" str) 22 4))))))
  (pdb-sub-markregion))

(defun pdb--atom-xyz-at-bol (bol)
  "Return (X Y Z) coordinates for the ATOM line at BOL."
  (list
   (string-to-number
    (buffer-substring-no-properties (+ bol 30) (+ bol 38)))
   (string-to-number
    (buffer-substring-no-properties (+ bol 38) (+ bol 46)))
   (string-to-number
    (buffer-substring-no-properties (+ bol 46) (+ bol 54)))))

(defun pdb--parse-number-list (string min-count max-count)
  "Parse whitespace-separated numbers in STRING.
Require MIN-COUNT to MAX-COUNT numeric tokens."
  (let ((tokens (split-string (string-trim string)
                              (rx (one-or-more (any " \t"))) t)))
    (unless (and (>= (length tokens) min-count)
                 (<= (length tokens) max-count))
      (user-error "ERROR[PDB]: Expected %d to %d numbers"
                  min-count max-count))
    (dolist (token tokens)
      (unless (string-match-p pdb--number-regexp token)
        (user-error "ERROR[PDB]: Invalid number %s" token)))
    (mapcar #'string-to-number tokens)))

(defun pdb-increment-fractional (b e pdb-test-string)
  "Translate selected atoms by given fractional vector."
  (interactive "r \nsGive fractional vector (3 numbers, space delimited): ")
  (let* ((vec (pdb--parse-number-list pdb-test-string 3 3))
	     (xadd (nth 0 vec))
	     (yadd (nth 1 vec))
	     (zadd (nth 2 vec)))
    (pdb-sub-defineregion b e)
    (pdb-change-orth2frac pdb-start-user-region pdb-end-user-region)
    (pdb-increment-xyz pdb-start-user-region pdb-end-user-region
                       (format "%f %f %f" xadd yadd zadd))
    (pdb-change-frac2orth pdb-start-user-region pdb-end-user-region)
    (pdb-sub-markregion)))

(defun pdb-scale-xyz (b e sf)
  "Scale coordinates by given factor.

If one number is given, x,y and z are scaled by this number.
If 3 numbers given, they apply to x,y and z independently."
  (interactive "r \nsScale factor (1 number or 3 numbers): ")
  (pdb-sub-defineregion b e)
  (let* ((raw-factors (pdb--parse-number-list sf 1 3))
         (factors (cond ((= (length raw-factors) 1)
                         (list (car raw-factors)
                               (car raw-factors)
                               (car raw-factors)))
                        ((= (length raw-factors) 3) raw-factors)
                        (t (user-error
                            "ERROR[PDB]: Expected 1 or 3 numbers"))))
	     (xadd (nth 0 factors))
	     (yadd (nth 1 factors))
	     (zadd (nth 2 factors)))
    (while
        (and
         (progn
           (re-search-forward pdb--re-atom-hetatm-nospace
                              pdb-end-user-region 1 nil))
	     (not
          (progn
		    (pdb-sub-pad)
            (let ((xyz (pdb--atom-xyz-at-bol
                       (line-beginning-position))))
	          (pdb-sub-change2
               (format "%8.3f%8.3f%8.3f"
                       (* xadd (elt xyz 0))
                       (* yadd (elt xyz 1))
                       (* zadd (elt xyz 2)))
               30 24))))))
    (pdb-sub-markregion)))

(defun pdb-increment-xyz (b e pdb-test-string)
  "Translate selected atoms by given vector."
  (interactive "r \nsGive vector (3 numbers, space delimited): ")
  (let* ((li (pdb--parse-number-list pdb-test-string 3 3))
	     (xadd (nth 0 li))
	     (yadd (nth 1 li))
	     (zadd (nth 2 li)))
    (pdb-sub-defineregion b e)
    (while
        (and
         (progn
		   (re-search-forward pdb--re-atom-hetatm-nospace
                              pdb-end-user-region 1 nil))
		     (not
              (progn
		        (pdb-sub-pad)
                (let ((str (pdb--atom-xyz-at-bol
                           (line-beginning-position))))
			      (pdb-sub-change2
                   (format "%8.3f%8.3f%8.3f"
                           (+ (elt str 0) xadd)
                           (+ (elt str 1) yadd)
                           (+ (elt str 2) zadd))
                   30 24)))))))
  (pdb-sub-markregion))

(defun pdb-change-frac2orth (b e)
  "Change fractional to orthogonal coordinates"
  (interactive "r")
  (pdb-sub-defineregion b e)
  (if (eq (elt pdb-cell-local 1) 0)
      (call-interactively 'pdb-data-cell))
  (while (< (point) pdb-end-user-region)
    (re-search-forward pdb--re-atom-hetatm-nospace pdb-end-user-region 1 nil)
    (cond
      ((< (point) pdb-end-user-region)
	   (pdb-sub-pad)
	   (let* ((frac
                (pdb--atom-xyz-at-bol (line-beginning-position)))
		      (newx (+ (* (elt pdb-frac2orth-local 0) (elt frac 0))
                       (* (elt pdb-frac2orth-local 1) (elt frac 1))
                       (* (elt pdb-frac2orth-local 2) (elt frac 2))))
		      (newy (+ (* (elt pdb-frac2orth-local 4) (elt frac 1))
                       (* (elt pdb-frac2orth-local 5) (elt frac 2))))
		      (newz (* (elt pdb-frac2orth-local 8) (elt frac 2))))
	     (pdb-sub-change2 (format "%8.3f%8.3f%8.3f" newx newy newz) 30 24)))))
  (pdb-sub-markregion))

(defun pdb-change-orth2frac (b e)
  "Change orthogonal to fractional coordinates."
  (interactive "r")
  (pdb-sub-defineregion b e)
  (if (eq (elt pdb-cell-local 1) 0)
      (call-interactively 'pdb-data-cell))
  (while (< (point) pdb-end-user-region)
    (re-search-forward pdb--re-atom-hetatm-nospace pdb-end-user-region 1 nil)
    (cond ((< (point) pdb-end-user-region)
	       (pdb-sub-pad)
	       (let* ((orth
                    (pdb--atom-xyz-at-bol (line-beginning-position)))
		          (newx (+ (* (elt pdb-orth2frac-local 0) (elt orth 0))
                           (* (elt pdb-orth2frac-local 1) (elt orth 1))
                           (* (elt pdb-orth2frac-local 2) (elt orth 2))))
		          (newy (+ (* (elt pdb-orth2frac-local 4) (elt orth 1))
                           (* (elt pdb-orth2frac-local 5) (elt orth 2))))
		          (newz (* (elt pdb-orth2frac-local 8) (elt orth 2))))
	         (pdb-sub-change2
              (format "%8.3f%8.3f%8.3f" newx newy newz) 30 24)))))
  (pdb-sub-markregion))

(defun pdb-increment-matrix (b e rm)
  "Rotate selected atoms by given 3x3 matrix."
  (interactive "r \nsGive matrix (9 numbers, space delimited): ")
  (let* ((rm (pdb--parse-number-list rm 9 9)))
    (pdb-sub-defineregion b e)
    (while (< (point) pdb-end-user-region)
      (re-search-forward pdb--re-atom-hetatm-nospace pdb-end-user-region  1 nil)
      (cond
        ((< (point) pdb-end-user-region)
	     (pdb-sub-pad)
	     (let* ((xyz
                  (pdb--atom-xyz-at-bol (line-beginning-position)))
		        (nx (+ (* (nth 0 rm) (nth 0 xyz))
                       (* (nth 1 rm ) (nth 1 xyz))
                       (* (nth 2 rm ) (nth 2 xyz))))
		        (ny (+ (* (nth 3 rm) (nth 0 xyz))
                       (* (nth 4 rm ) (nth 1 xyz))
                       (* (nth 5 rm ) (nth 2 xyz))))
		        (nz (+ (* (nth 6 rm) (nth 0 xyz))
                       (* (nth 7 rm ) (nth 1 xyz))
                       (* (nth 8 rm ) (nth 2 xyz)))))
	       (pdb-sub-change2 (format "%8.3f%8.3f%8.3f" nx ny nz) 30 24))))))
  (pdb-sub-markregion))

(defun pdb-increment-euler (b e pdb-test-string)
  "Rotate selected atoms by given euler triplet."
  (interactive "r \nsGive eulers (3 numbers, space delimited): ")
  (pdb-sub-defineregion b e)
  (let* ((pdb-test-vector (pdb--parse-number-list pdb-test-string 3 3))
	     (rad (/ 3.141593 180))
	     (al (* rad (nth 0 pdb-test-vector)))
	     (be (* rad (nth 1 pdb-test-vector)))
	     (ga (* rad (nth 2 pdb-test-vector)))
	     (rm (list
	          (- (* (cos al) (cos be) (cos ga)) (* (sin al) (sin ga)))
	          (- (* -1 (cos al) (cos be) (sin ga)) (* (sin al) (cos ga)))
	          (* (cos al) (sin be))
	          (+ (* (sin al) (cos be) (cos ga)) (* (cos al) (sin ga)))
	          (- (* (cos al) (cos ga)) (* (sin al) (cos be) (sin ga)))
	          (* (sin al) (sin be))
	          (* -1 (sin be) (cos ga))
	          (* (sin be) (sin ga))
	          (cos be))))
    (message
     (format "Matrix: %f %f %f %f %f %f %f %f %f"
             (elt rm 0)
             (elt rm 1)
             (elt rm 2)
             (elt rm 3)
             (elt rm 4)
             (elt rm 5)
             (elt rm 6)
             (elt rm 7)
             (elt rm 8)))
    (pdb-increment-matrix
     b e
     (format "%f %f %f %f %f %f %f %f %f"
             (elt rm 0)
             (elt rm 1)
             (elt rm 2)
             (elt rm 3)
             (elt rm 4)
             (elt rm 5)
             (elt rm 6)
             (elt rm 7)
             (elt rm 8))))
  (pdb-sub-markregion))

(defun pdb-increment-centroid (b e pdb-test-string)
  "Translate selected atoms by given vector."
  (interactive "r \nsGive vector (3 numbers, space delimited): ")
  (let* ((inc (pdb--parse-number-list pdb-test-string 3 3))
	     (vec (make-list 3 0))
	     (cnt 0)
	     (xyz (make-list 3 0))
	     (str ""))
    ;; first pass to calculate average
    (pdb-sub-defineregion b e)
    (while (< (point) pdb-end-user-region)
      (re-search-forward pdb--re-atom-hetatm-nospace pdb-end-user-region  1 nil)
      (cond ((< (point) pdb-end-user-region)
	         ;; get current xyz
	         (setq xyz
                   (pdb--atom-xyz-at-bol (line-beginning-position)))
	         ;; add current xyz to running total (vec)
	         (setq vec (vector (+ (elt xyz 0) (elt vec 0))
                               (+ (elt xyz 1) (elt vec 1))
                               (+ (elt xyz 2) (elt vec 2))))
	         ;; keep count of atoms
	         (setq cnt (+ cnt 1)))))
    ;; calculate average xyz and store in pdb-test-vec
    (when (zerop cnt)
      (user-error "ERROR[PDB]: No ATOM/HETATM records in region"))
    (setq vec (vector (/ (elt vec 0) cnt)
                      (/ (elt vec 1) cnt)
                      (/ (elt vec 2) cnt)))
    (message (format "Old centroid: %8.3f %8.3f %8.3f"
                     (elt vec 0) (elt vec 1) (elt vec 2)))
    ;; second pass to adjust numbers
    (goto-char pdb-start-user-region)
    (while (< (point) pdb-end-user-region)
      (re-search-forward pdb--re-atom-hetatm-nospace pdb-end-user-region 1 nil)
      (cond
        ((< (point) pdb-end-user-region)
	     (pdb-sub-pad)
	     (setq str (pdb--atom-xyz-at-bol (line-beginning-position)))
	     (pdb-sub-change2
          (format "%8.3f%8.3f%8.3f"
                  (- (elt str 0) (- (elt vec 0) (elt inc 0)))
                  (- (elt str 1) (- (elt vec 1) (elt inc 1)))
                  (- (elt str 2) (- (elt vec 2) (elt inc 2))))
          30 24))))
    (pdb-sub-markregion)))

;; RENUMBER
(defun pdb-renumber-atoms (b e pdb-start-number)
  "Renumber selected atoms consecutively."
  (interactive "r \nnRenumber atoms, starting at?: ")
  (if (= pdb-start-number 0) (setq pdb-start-number 1))
  (pdb-sub-defineregion b e)
  (let ((i (- pdb-start-number 1)))
    (while (and (< (point) pdb-end-user-region)
                (re-search-forward
                 pdb--re-atom-hetatm-ter-anisou
                 pdb-end-user-region t))
      (unless (string=
               (buffer-substring (line-beginning-position)
                                 (+ 6 (line-beginning-position)))
               "ANISOU")
        (setq i (+ 1 i)))
      (goto-char (+ (line-beginning-position) 11))
      (delete-char -5)
      (insert (format "%5s" (int-to-string i))))
    (pdb-sub-markregion)))

(defun pdb-renumber-waters (b e pdb-start-number)
  "Renumber selected waters consecutively."
  (interactive "r \nnRenumber waters, starting at?: ")
  (if (= pdb-start-number 0) (setq pdb-start-number 1))
  (pdb-sub-defineregion b e)
  (let ((i (- pdb-start-number 1)))
    (while (and (< (point) pdb-end-user-region)
                (re-search-forward
                 pdb--re-atom-hetatm
                 pdb-end-user-region t))
      (let ((residue
             (string-trim
              (buffer-substring
               (+ (line-beginning-position) 17)
               (+ (line-beginning-position) 20)))))
        (when (member residue '("HOH" "WAT" "H2O" "D2O" "DOD"))
          (setq i (+ 1 i))
          (goto-char (+ (line-beginning-position) 26))
          (delete-char -4)
          (insert (format "%4s" (int-to-string i))))))
    (pdb-sub-markregion)))

;;TIDY UP
(defun pdb-tidy-atom2hetatm (b e)
  "Replace selected ATOMs with HETATM."
  (interactive "r")
  (pdb-sub-defineregion b e)
  (goto-char pdb-start-user-region)
  (while
      (and
       (progn
		 (re-search-forward pdb--re-atom pdb-end-user-region 1 nil))
	   (not (progn
		      (beginning-of-line)
		      (delete-char 6)
		      (insert "HETATM")))))
  (pdb-sub-markregion))

(defun pdb-tidy-hetatm2atom (b e)
  "Replace selected HETATMS with ATOM."
  (interactive "r")
  (pdb-sub-defineregion b e)
  (goto-char pdb-start-user-region)
  (while
      (and
       (progn
		 (re-search-forward pdb--re-hetatm pdb-end-user-region 1 nil))
	   (not (progn
		      (beginning-of-line)
		      (delete-char 6)
		      (insert "ATOM  ")))))
  (pdb-sub-markregion))

(defun pdb-tidy-ca  (b e)
  "Reduce to CAs only."
  (interactive "r")
  (pdb-sub-defineregion b e)
  (while (< (point) pdb-end-user-region)
    (re-search-forward pdb--re-bol-nonl
                       pdb-end-user-region pdb-end-user-region nil)
    (if (and (< (point) pdb-end-user-region)
             (not (or (looking-at (rx "TOM  " (repeat 5 nonl) "  " "CA"))
                      (looking-at (rx "ETATM" (repeat 5 nonl) "  " "CA")))))
	    (progn
	      (beginning-of-line)
	      (setq pdb-end-user-region
                (- pdb-end-user-region
                   (+ 1 (- (line-end-position) (line-beginning-position)))))
	      (kill-line))))
  (pdb-sub-markregion))

(defun pdb-tidy-dehydrogenate (b e)
  "Remove hydrogen atoms."
  (interactive "r")
  (pdb-sub-defineregion b e)
  (let ((end (copy-marker pdb-end-user-region)))
    (unwind-protect
        (progn
          (while (re-search-forward
                  (rx bol (or "ATOM  " "HETATM")
                      (repeat 5 nonl) " " (optional nonl) "H"
                      (zero-or-more nonl) eol)
                  end t)
            (beginning-of-line)
            (kill-line))
          (setq pdb-end-user-region (marker-position end)))
      (set-marker end nil)))
  (pdb-sub-markregion))

(defun pdb-tidy-end ()
  "Add END at the end of the file if it contains coordinates."
  (interactive)
  (goto-char (point-min))
  (delete-matching-lines pdb--re-end-word)
  (when (save-excursion
          (goto-char (point-min))
          (re-search-forward
           pdb--re-atom-hetatm-anisou-ter-nospace nil t))
    (goto-char (point-max))
    (unless (bolp)
      (insert "\n"))
    (insert "END\n")))

(defun pdb-tidy-polyalanine (b e)
  "Reduce to poly-ALA (leave GLY as GLY)."
  (interactive "r")
  (pdb-sub-defineregion b e)
  (let ((end (copy-marker pdb-end-user-region)))
    (unwind-protect
        (progn
          (while (re-search-forward pdb--re-bol-nonl end t)
            (if (not
                 (looking-at
                  (rx "TOM  " (repeat 5 nonl) "  "
                      (or "CA" "C " "O " "N " "CB") "  "
                      (or "ALA" "CYS" "ASP" "GLU" "PHE" "GLY" "HIS"
                          "ILE" "LYS" "LEU" "MET" "ASN" "PRO" "GLN"
                          "ARG" "SER" "THR" "VAL" "TRP" "TYR"))))
                (progn
                  (beginning-of-line)
                  (kill-line))
              (unless (string=
                       "GLY"
                       (buffer-substring (+ (line-beginning-position) 17)
                                         (+ (line-beginning-position) 20)))
                (goto-char (+ (line-beginning-position) 20))
                (delete-char -3)
                (insert "ALA"))))
          (setq pdb-end-user-region (marker-position end)))
      (set-marker end nil)))
  (pdb-sub-markregion))

(defun pdb-tidy-xyz ()
  "Delete all non-ATOM/HETATM records."
  (interactive)
  (goto-char (point-min))
  (delete-non-matching-lines pdb--re-atom-hetatm-nospace))

(defun pdb-tidy-alter ()
  "Delete all alternate conformers leaving only A."
  (interactive)
  (goto-char (point-min))
  (delete-non-matching-lines
   (rx bol (or "ATOM  " "HETATM")
       (repeat 5 nonl) " " (repeat 4 nonl)
       (or " " "A"))))

(defun pdb-tidy-amino ()
  "Delete all non-protein records."
  (interactive)
  (goto-char (point-min))
  (delete-non-matching-lines
   (rx bol (or "ATOM  " "HETATM")
       (repeat 10 nonl) " "
       (or "ALA" "CYS" "ASP" "GLU" "PHE" "GLY" "HIS" "ILE" "LYS"
           "LEU" "MET" "ASN" "PRO" "GLN" "ARG" "SER" "THR" "VAL"
           "TRP" "TYR"))))

;; MISCELLANEOUS
(defun pdb--previous-atom-serial (pos)
  "Return serial of the last ATOM/HETATM before POS, or 0."
  (save-excursion
    (goto-char pos)
    (if (re-search-backward pdb--re-atom-hetatm nil t)
        (string-to-number
         (buffer-substring-no-properties
          (+ (line-beginning-position) 6)
          (+ (line-beginning-position) 11)))
      0)))

(defun pdb-new-residue (pdb-test-number pdb-test-string
                         &optional defer-renumber)
  "Insert residue."
  (interactive "nResidue number: \nsResidue type (3-letter or 1-letter): ")
  (let* ((input (upcase (string-trim pdb-test-string)))
         (resname (or (cdr (assoc-string input pdb-amino-lookup))
                      (and (assoc-string input pdb-record-lookup) input))))
    (unless (and resname
                 (assoc-string resname pdb-record-lookup))
      (user-error "ERROR[PDB]: Unknown residue type %s" pdb-test-string))
    (setq pdb-test-string resname))
  (let* ((insert-start (line-beginning-position))
         (start-serial
          (unless defer-renumber
            (1+ (pdb--previous-atom-serial insert-start)))))
    (goto-char insert-start)
    (setq pdb-start-user-region insert-start)
  (let
      ((str
	     "ATOM      1  N   GLY A   1      -0.527   1.359   0.000  1.00 20.00           N
ATOM      2  CA  GLY A   1       0.000   0.000   0.000  1.00 20.00           C
ATOM      3  C   GLY A   1       1.525   0.000   0.000  1.00 20.00           C
ATOM      4  O   GLY A   1       2.155   1.057   0.000  1.00 20.00           O\n"))
    (let ((str (concat str (cdr (assoc-string pdb-test-string pdb-record-lookup)))))
      (insert str)))
  (let ((insert-end (copy-marker (point))))
    (unless defer-renumber
      (pdb-renumber-atoms insert-start (marker-position insert-end)
                            start-serial))
    (let ((end (marker-position insert-end)))
      (setq pdb-start-user-region insert-start
            pdb-end-user-region end)
      (pdb-sub-markregion)
      (pdb-change-type insert-start end pdb-test-string)
      (pdb-change-residue insert-start end pdb-test-number))
    (set-marker insert-end nil))
  (setq pdb-test-number (+ pdb-test-number 1))))

(defun pdb-new-base (pdb-test-number pdb-test-string
                      &optional defer-renumber terminal)
  "Insert a DNA or RNA nucleotide residue.
PDB-TEST-STRING accepts DNA codes DA/DC/DG/DT or RNA codes
A/C/G/U; T is accepted as an alias for DT.  With a prefix argument,
insert a 5'-terminal unphosphorylated residue.  Optional TERMINAL
may be `five-prime', `five-prime-phosphate', or nil for an internal
residue."
  (interactive
   (let ((number (read-number "Residue number: "))
         (kind (read-string
                "Base type (DNA: DA/DC/DG/DT; RNA: A/C/G/U): ")))
     (list number kind nil
           (when current-prefix-arg 'five-prime))))
  (let* ((spec (pdb--nucleotide-spec pdb-test-string))
         (res-name (nth 0 spec))
         (text (pdb--nucleotide-residue-text spec pdb-test-number terminal))
         (insert-start (line-beginning-position))
         (start-serial
          (unless defer-renumber
            (1+ (pdb--previous-atom-serial insert-start)))))
    (goto-char insert-start)
    (setq pdb-start-user-region insert-start)
    (insert text)
    (let ((insert-end (copy-marker (point))))
      (unless defer-renumber
        (pdb-renumber-atoms insert-start (marker-position insert-end)
                            start-serial))
      (let ((end (marker-position insert-end)))
        (setq pdb-start-user-region insert-start
              pdb-end-user-region end)
        (pdb-sub-markregion)
        (pdb-change-type insert-start end res-name)
        (pdb-change-residue insert-start end pdb-test-number))
      (set-marker insert-end nil))
    (setq pdb-test-number (+ pdb-test-number 1))))

(defun pdb-new-sequence (pdb-test-number pdb-test-string)
  "Create dummy residues from sequence.

Reads in start number and a single letter code sequence,
ignoring anything but standard 20 amino acids."
  (interactive
   "nNumber of first residue: \nsInput sequence (single letter): ")
  (let* ((i 0)
         (insert-start (line-beginning-position))
        (start-serial (1+ (pdb--previous-atom-serial insert-start)))
        (inserted nil))
    (while (< i (length pdb-test-string))
      (let ((str (upcase (substring pdb-test-string i (1+ i)))))
        (when (string-match (rx (any "ACDEFGHIKLMNPQRSTVWY")) str)
          (pdb-new-residue (+ pdb-test-number i) str t)
          (setq inserted t)))
      (setq i (1+ i)))
    (when inserted
      (pdb-renumber-atoms insert-start (point-max) start-serial))))

(defun pdb-new-dnaseq (pdb-test-number pdb-test-string)
  "Create dummy DNA bases from sequence.
Reads in start number and a single letter code sequence,
ignoring anything but standard DNA bases A/C/G/T."
  (interactive
   "nNumber of first residue: \nsInput sequence (single letter): ")
  (let* ((i 0)
         (insert-start (line-beginning-position))
         (insert-end (copy-marker (point) t))
         (start-serial (1+ (pdb--previous-atom-serial insert-start)))
         (inserted nil)
         (mapping '(("A" . "DA") ("C" . "DC")
                    ("G" . "DG") ("T" . "DT"))))
    (while (< i (length pdb-test-string))
      (let ((str (upcase (substring pdb-test-string i (1+ i)))))
        (when (string-match (rx (any "ACGT")) str)
          (let ((code (cdr (assoc str mapping)))
                (terminal nil))
            (unless inserted
              (setq terminal
                    (if pdb-nucleotide-5prime-phosphate
                        'five-prime-phosphate
                      'five-prime)))
            (pdb-new-base (+ pdb-test-number i) code t terminal)
            (setq inserted t))))
      (setq i (1+ i)))
    (when inserted
      (pdb-renumber-atoms insert-start (marker-position insert-end)
                          start-serial))
    (set-marker insert-end nil)))

(defun pdb-new-rnaseq (pdb-test-number pdb-test-string)
  "Create dummy RNA bases from sequence.
Reads in start number and a single letter code sequence,
ignoring anything but standard RNA bases A/C/G/U."
  (interactive
   "nNumber of first residue: \nsInput sequence (single letter): ")
  (let* ((i 0)
         (insert-start (line-beginning-position))
         (insert-end (copy-marker (point) t))
         (start-serial (1+ (pdb--previous-atom-serial insert-start)))
         (inserted nil)
         (mapping '(("A" . "A") ("C" . "C")
                    ("G" . "G") ("U" . "U"))))
    (while (< i (length pdb-test-string))
      (let ((str (upcase (substring pdb-test-string i (1+ i)))))
        (when (string-match (rx (any "ACGU")) str)
          (let ((code (cdr (assoc str mapping)))
                (terminal nil))
            (unless inserted
              (setq terminal
                    (if pdb-nucleotide-5prime-phosphate
                        'five-prime-phosphate
                      'five-prime)))
            (pdb-new-base (+ pdb-test-number i) code t terminal)
            (setq inserted t))))
      (setq i (1+ i)))
    (when inserted
      (pdb-renumber-atoms insert-start (marker-position insert-end)
                          start-serial))
    (set-marker insert-end nil)))

(defun pdb-change-mutate (pdb-test-string)
  "Mutate current residue.

Replaces residue with new one and r/t's onto N-CA-C."
  (interactive "sResidue type: ")
  (if (< (length pdb-test-string) 1)
      (error "ERROR[PDB]: Sequence is required"))
  (pdb-select-residue)
  (pdb-back-residue)
  (re-search-forward (rx bol "ATOM  " (repeat 5 nonl) "  N "))
  (let ((start-point (line-beginning-position))
	    (_pdb-test-string2 (cdr (assoc-string pdb-test-string pdb-amino-lookup)))
	    (ntrue
          (pdb--atom-xyz-at-bol (line-beginning-position)))
	    (chain (buffer-substring (+ (line-beginning-position) 21)
                                 (+ (line-beginning-position) 22)))
	    (iresn (string-to-number
                (buffer-substring (+ (line-beginning-position) 22)
                                  (+ (line-beginning-position) 26)))))
    (re-search-forward (rx bol "ATOM  " (repeat 5 nonl) "  CA"))
    (let ((atrue
            (pdb--atom-xyz-at-bol (line-beginning-position))))
      (re-search-forward (rx bol "ATOM  " (repeat 5 nonl) "  C "))
      (let ((ctrue
              (pdb--atom-xyz-at-bol (line-beginning-position))))
	    (re-search-forward (rx bol "ATOM  " (repeat 5 nonl) "  O "))
	    (let ((otrue
                (pdb--atom-xyz-at-bol (line-beginning-position))))
	      (let* ((an1 (list (- (elt ntrue 0) (elt atrue 0))
                            (- (elt ntrue 1) (elt atrue 1))
                            (- (elt ntrue 2) (elt atrue 2))))
		         (ac1 (list (- (elt ctrue 0) (elt atrue 0))
                            (- (elt ctrue 1) (elt atrue 1))
                            (- (elt ctrue 2) (elt atrue 2))))
		         (an2 (list -0.527   1.359   0.000))
		         (ac2 (list  1.525   0.000   0.000))
		         (angle1 (pdb-sub-anglerad an1 an2))
		         (vector1 (pdb-sub-cross an1 an2))
		         (rm1 (pdb-sub-rot2mat angle1 vector1))
		         (xyz2 (pdb-sub-vecxmat ac2 rm1))
		         (ncx1 (pdb-sub-cross ac1 an1  ))
		         (cx1 (pdb-sub-cross an1 ncx1))
		         (ncx2 (pdb-sub-cross xyz2 an1 ))
		         (cx2 (pdb-sub-cross an1 ncx2))
		         (angle2 (* -1 (pdb-sub-anglerad cx1 cx2)))
		         (vector2 an1)
		         (rm2 (pdb-sub-rot2mat angle2 vector2))
		         (rm3 (pdb-sub-matxmat rm2 rm1)))
	        (pdb-forward-residue)
	        (delete-region (point) (mark))
	        (pdb-new-residue -999 pdb-test-string)
	        (pdb-select-zone "A-999 A-999")
	        (pdb-increment-matrix
             (mark) (point)
             (format "%f %f %f %f %f %f %f %f %f"
                     (elt rm3 0)
                     (elt rm3 1)
                     (elt rm3 2)
                     (elt rm3 3)
                     (elt rm3 4)
                     (elt rm3 5)
                     (elt rm3 6)
                     (elt rm3 7)
                     (elt rm3 8)))
	        (pdb-increment-xyz
             (mark) (point)
             (format "%f %f %f" (elt atrue 0) (elt atrue 1) (elt atrue 2)))
	        (pdb-change-residue (mark)  (point) iresn)
	        (pdb-change-chain  (mark) (point) chain)
	        (goto-char start-point)
	        (re-search-forward (rx bol "ATOM  " (repeat 5 nonl) "  N "))
	        (delete-region (+ (line-beginning-position) 30)
                           (+ (line-beginning-position) 54))
	        (goto-char  (+ (line-beginning-position) 30))
	        (insert (format "%8.3f%8.3f%8.3f"
                            (elt ntrue 0)
                            (elt ntrue 1)
                            (elt ntrue 2)))
	        (re-search-forward (rx bol "ATOM  " (repeat 5 nonl) "  CA"))
	        (delete-region (+ (line-beginning-position) 30)
                           (+ (line-beginning-position) 54))
	        (goto-char  (+ (line-beginning-position) 30))
	        (insert (format "%8.3f%8.3f%8.3f"
                            (elt atrue 0)
                            (elt atrue 1)
                            (elt atrue 2)))
	        (re-search-forward (rx bol "ATOM  " (repeat 5 nonl) "  C "))
	        (delete-region (+ (line-beginning-position) 30)
                           (+ (line-beginning-position) 54))
	        (goto-char  (+ (line-beginning-position) 30))
	        (insert (format "%8.3f%8.3f%8.3f"
                            (elt ctrue 0)
                            (elt ctrue 1)
                            (elt ctrue 2)))
	        (re-search-forward (rx bol "ATOM  " (repeat 5 nonl) "  O "))
	        (delete-region (+ (line-beginning-position) 30)
                           (+ (line-beginning-position) 54))
	        (goto-char  (+ (line-beginning-position) 30))
	        (insert (format "%8.3f%8.3f%8.3f"
                            (elt otrue 0)
                            (elt otrue 1)
                            (elt otrue 2)))))))))

(defun pdb--valid-cell-p (cell)
  "Return non-nil if CELL describes a valid unit cell."
  (and (> (nth 0 cell) 0)
       (> (nth 1 cell) 0)
       (> (nth 2 cell) 0)
       (> (nth 3 cell) 0) (< (nth 3 cell) 180)
       (> (nth 4 cell) 0) (< (nth 4 cell) 180)
       (> (nth 5 cell) 0) (< (nth 5 cell) 180)
       (let* ((radians (/ (asin 1) 90))
              (cos-a (cos (* radians (nth 3 cell))))
              (cos-b (cos (* radians (nth 4 cell))))
              (cos-g (cos (* radians (nth 5 cell)))))
         (> (- (+ 1.0 (* 2.0 cos-a cos-b cos-g))
               (+ (* cos-a cos-a)
                  (* cos-b cos-b)
                  (* cos-g cos-g)))
            1.0e-9))))

(defun pdb-data-cell (pdb-test-string)
  "Define unit cell."
  (interactive "sPlease define unit cell (6 numbers, space delimited): ")
  (let ((tokens (split-string (string-trim pdb-test-string)
                              (rx (one-or-more (any " \t"))) t)))
    (unless (= (length tokens) 6)
      (user-error "ERROR[PDB]: Exactly 6 numbers required"))
    (dolist (token tokens)
      (unless (string-match-p pdb--number-regexp token)
        (user-error "ERROR[PDB]: Invalid number %s" token)))
    (let ((cell (mapcar #'string-to-number tokens)))
      (unless (pdb--valid-cell-p cell)
        (user-error "ERROR[PDB]: Invalid unit cell dimensions or angles"))
      (setq pdb-cell-local cell)))
  ;; Derive fractionalisation matrices
  (pdb-sub-orth2frac)
  (pdb-sub-frac2orth)
  ;; Write new or replace old CRYST1 record
  (save-excursion
    (goto-char (point-min))
    (if (re-search-forward pdb--re-cryst1 nil t 1)
        (progn (goto-char (line-beginning-position))
               (kill-line)))
    (insert
     (concat "CRYST1"
             (format "%9.3f%9.3f%9.3f%7.2f%7.2f%7.2f %-s"
                     (elt pdb-cell-local 0)
                     (elt pdb-cell-local 1)
                     (elt pdb-cell-local 2)
                     (elt pdb-cell-local 3)
                     (elt pdb-cell-local 4)
                     (elt pdb-cell-local 5)
                     pdb-spacegroup-local)
             "\n"))))

(defun pdb-data-spacegroup (pdb-test-string)
  "Define spacegroup."
  (interactive "sPlease define spacegroup: ")
  (setq pdb-spacegroup-local pdb-test-string))

;; Non-interactive Subroutines
;; pdb-specific
(defun pdb-sub-pad ()
  "Pad out end of each line to char 80 with sensible values."
  (when (< (- (line-end-position) (line-beginning-position)) 80)
  (let* (str
         (rectyp (buffer-substring-no-properties
                  (line-beginning-position)
                  (min (+ 6 (line-beginning-position))
                       (line-end-position))))
	     (diff (- (line-end-position) (line-beginning-position)))
	     (diff2 (- 80 diff)))
    (cond
      ((string= rectyp "ATOM  ")
	   (setq str "ATOM      1  CA  ALA A   1       0.000   0.000   0.000  1.00 20.00              "))
	  ((string= rectyp  "HETATM")
	   (setq str "HETATM    1  C1  UNK A   1       0.000   0.000   0.000  1.00 20.00              "))
	  ((string= rectyp  "TER   ")
	   (setq str "TER       1      ALA A   1                                                      "))
	  ((string= rectyp  "ANISOU")
	   (setq str "ANISOU    1  CA  ALA A   1     2564   3236   4519    555  -1067    578          ")))
    (when (and str (< diff 80))
      (goto-char (line-end-position))
      (insert (substring str (* -1 diff2)))
      (when pdb-end-user-region
        (setq pdb-end-user-region (+ diff2 pdb-end-user-region)))))))

(defun pdb-sub-defineregion (b e)
  "Sort out region limits to cover complete records."
  (goto-char (- e 1))
  (cond ((< (line-end-position) (point-max))
	     (setq e (+ (line-end-position) 1 )))
	    ((= (line-end-position) (point-max))
	     (setq e (line-end-position))))
  (setq pdb-end-user-region e)
  (goto-char b)
  (setq pdb-start-user-region (line-beginning-position))
  (goto-char pdb-start-user-region))

(defun pdb-sub-markregion ()
  "Mark out region."
  (goto-char pdb-end-user-region)
  (set-mark pdb-start-user-region)
  (pdb--activate-region))

(defun pdb-sub-change ( pdb-test-string start length)
  "Change given string at given position."
  (while (< (point) pdb-end-user-region)
    (cond ((< start 30)
	       (if (> start 15)
	           (re-search-forward
                pdb--re-atom-hetatm-anisou-ter nil 1 nil)
	         (re-search-forward
              pdb--re-atom-hetatm-anisou-nospace nil 1 nil)))
	      ((> start 29)
	       (re-search-forward pdb--re-atom-hetatm-nospace nil 1 nil)))
    (cond ((< (point) pdb-end-user-region)
	       (pdb-sub-change2 pdb-test-string start length)))))

(defun pdb-sub-change2 (pdb-test-string start length)
  (pdb-sub-pad)
  (delete-region (+ (line-beginning-position) start)
                 (+ (line-beginning-position) (+ start length)))
  (goto-char  (+ (line-beginning-position) start))
  (insert pdb-test-string))

(defun pdb-sub-orth2frac ()
  "Store orth2frac matrix in `pdb-orth2frac-local'."
  (let* ((t11 (/ (asin 1) 90))
	     (als (* t11 (elt pdb-cell-local 3)))
	     (bes (* t11 (elt pdb-cell-local 4)))
	     (gas (* t11 (elt pdb-cell-local 5)))
	     (t11 (/ 1 (elt pdb-cell-local 0)))
	     (t12 (/ (* -1 (cos gas)) (* (sin gas) (elt pdb-cell-local 0))))
	     (t22 (/ 1 (* (elt pdb-cell-local 1) (sin gas) )))
	     (cosalstar (/ (- (* (cos gas) (cos bes)) (cos als))
                       (* (sin bes) (sin gas))))
	     (cosbestar (/ (- (* (cos gas) (cos als)) (cos bes))
                       (* (sin als) (sin gas))))
	     (sinalstar (sqrt (- 1 (* cosalstar cosalstar))))
	     (v (* (elt pdb-cell-local 0)
               (elt pdb-cell-local 1)
               (elt pdb-cell-local 2)
               sinalstar
               (sin bes)
               (sin gas)))
	     (astar (/ (* (elt pdb-cell-local 1)
                      (elt pdb-cell-local 2)
                      (sin als))
                   v))
	     (bstar (/ (* (elt pdb-cell-local 0)
                      (elt pdb-cell-local 2)
                      (sin bes))
                   v))
	     (cstar (/ (* (elt pdb-cell-local 0)
                      (elt pdb-cell-local 1)
                      (sin gas))
                   v))
	     (t13 (* astar cosbestar))
	     (t23 (* bstar cosalstar))
	     (t33 cstar))
    (setq pdb-orth2frac-local (list t11 t12 t13 0 t22 t23 0 0 t33))))

(defun pdb-sub-frac2orth ()
  "Store frac2orth matrix `pdb-frac2orth-local'."
  (let* ((t11 (/ (asin 1) 90))
         (als (* t11 (elt pdb-cell-local 3)))
         (bes (* t11 (elt pdb-cell-local 4)))
         (gas (* t11 (elt pdb-cell-local 5)))
         (t22 (sin gas))
         (t12 (cos gas))
         (t13 (cos bes))
         (t33 (+ (* (sin als) (sin als))
                 (* (sin bes) (sin bes))
                 (* t22 t22)
                 (* 2 (cos als) t12  t13)
                 (* -1 2)))
         (t33 (/ (* (elt pdb-cell-local 2)
                    (sqrt t33))
                 t22))
         (t23 (/ (* (elt pdb-cell-local 2)
                    (- (cos als) (* t12 t13)))
                 t22))
         (t13 (* t13 (elt pdb-cell-local 2)))
         (t12 (* t12 (elt pdb-cell-local 1)))
         (t22 (* t22 (elt pdb-cell-local 1)))
         (t11 (elt pdb-cell-local 0)))
    (setq pdb-frac2orth-local (list t11 t12 t13 0 t22 t23 0 0 t33))))

;; Math
(defun pdb-sub-rot2mat (th v)
  "Convert angle + 1x3 vector to 3x3 rotation matrix."
  (let* ((mag (sqrt (+ (* (elt v 0) (elt v 0))
                       (* (elt v 1) (elt v 1))
                       (* (elt v 2) (elt v 2))))))
    (if (< mag 0.0001)
        (list 1 0 0 0 1 0 0 0 1)
      (let* ((x (/ (elt v 0) mag))
	             (y (/ (elt v 1) mag))
	             (z (/ (elt v 2) mag))
	             (c (cos th))
	             (s (sin th))
	             (c2 (- 1 c)))
	        (list
	         (+ (* c2 x x) c)
	         (+ (* c2 x y) (* s z))
	         (- (* c2 x z) (* s y))
	         (- (* c2 x y) (* s z))
	         (+ (* c2 y y) c)
	         (+ (* c2 y z) (* s x))
	         (+ (* c2 x z) (* s y))
	         (- (* c2 y z) (* s x))
	         (+ (* c2 z z) c))))))

(defun pdb-sub-matxmat (m1 m2)
  "Multiply two 3x3 matrices."
  (let* ((m10 (elt m1 0))
	     (m11 (elt m1 1))
	     (m12 (elt m1 2))
	     (m13 (elt m1 3))
	     (m14 (elt m1 4))
	     (m15 (elt m1 5))
	     (m16 (elt m1 6))
	     (m17 (elt m1 7))
	     (m18 (elt m1 8))
	     (m20 (elt m2 0))
	     (m21 (elt m2 1))
	     (m22 (elt m2 2))
	     (m23 (elt m2 3))
	     (m24 (elt m2 4))
	     (m25 (elt m2 5))
	     (m26 (elt m2 6))
	     (m27 (elt m2 7))
	     (m28 (elt m2 8)))
    (list (+ (* m10 m20) (* m11 m23) (* m12 m26))
	      (+ (* m10 m21) (* m11 m24) (* m12 m27))
	      (+ (* m10 m22) (* m11 m25) (* m12 m28))
	      (+ (* m13 m20) (* m14 m23) (* m15 m26))
	      (+ (* m13 m21) (* m14 m24) (* m15 m27))
	      (+ (* m13 m22) (* m14 m25) (* m15 m28))
	      (+ (* m16 m20) (* m17 m23) (* m18 m26))
	      (+ (* m16 m21) (* m17 m24) (* m18 m27))
	      (+ (* m16 m22) (* m17 m25) (* m18 m28)))))

(defun pdb-sub-vecxmat (v rm)
  "Multiply 1x3 vector by 3x3 matrix."
  (let* ((x (elt v 0))
	     (y (elt v 1))
	     (z (elt v 2))
	     (r0 (elt rm 0))
	     (r1 (elt rm 1))
	     (r2 (elt rm 2))
	     (r3 (elt rm 3))
	     (r4 (elt rm 4))
	     (r5 (elt rm 5))
	     (r6 (elt rm 6))
	     (r7 (elt rm 7))
	     (r8 (elt rm 8)))
    (list (+ (* x r0) (* y r1) (* z r2))
          (+ (* x r3) (* y r4) (* z r5))
          (+ (* x r6) (* y r7) (* z r8)))))

(defun pdb-sub-dihedral (p1 p2 p3 p4)
  "Calculate dihedral angle between four points in degrees."
  (let* ((v1 (list (-(elt p2 0) (elt p1 0))
                   (-(elt p2 1) (elt p1 1))
                   (-(elt p2 2) (elt p1 2))))
	     (v2 (list (-(elt p2 0) (elt p3 0))
                   (-(elt p2 1) (elt p3 1))
                   (-(elt p2 2) (elt p3 2))))
	     (v3 (list (-(elt p4 0) (elt p3 0))
                   (-(elt p4 1) (elt p3 1))
                   (-(elt p4 2) (elt p3 2))))
	     (p (pdb-sub-cross v1 v2))
	     (q (pdb-sub-cross v2 v3))
	     (theta (pdb-sub-angle p q))
	     (r (pdb-sub-cross p q))
	     (dot-v2-r (pdb-sub-dot v2 r))
	     (n (if (zerop dot-v2-r)
	            0
	          (/ dot-v2-r (abs dot-v2-r)))))
    (* n theta)))


(defun pdb-sub-cross (v1 v2)
  "Calculate cross product between 2 vectors."
  (list (- (* (elt v1 1) (elt v2 2)) (* (elt v1 2) (elt v2 1)))
	    (- (* (elt v1 2) (elt v2 0)) (* (elt v1 0) (elt v2 2)))
	    (- (* (elt v1 0) (elt v2 1)) (* (elt v1 1) (elt v2 0)))))

(defun pdb-sub-dot (v1 v2)
  "Calculate dot product between 2 vectors."
  (+ (* (elt v1 0) (elt v2 0))
     (* (elt v1 1) (elt v2 1))
     (* (elt v1 2) (elt v2 2))))

(defun pdb-sub-len (v1)
  "Calculate magnitude of vector."
  (sqrt (+ (*(elt v1 0) (elt v1 0))
           (* (elt v1 1) (elt v1 1))
           (* (elt v1 2) (elt v1 2)))))

(defun pdb-sub-angle (v1 v2)
  "Calculate angle (degrees) between 2 vectors."
  (* (pdb-sub-anglerad v1 v2) 57.29578))

(defun pdb-sub-anglerad (v1 v2)
  "Calculate angle (radians) between 2 vectors."
  (let* ((len1 (pdb-sub-len v1))
         (len2 (pdb-sub-len v2))
         (denominator (* len1 len2)))
    (if (zerop denominator)
        0.0
      (acos (max -1.0
                 (min 1.0
                      (/ (pdb-sub-dot v1 v2) denominator)))))))

;; Mouse bindings
(defun pdb-sub-mouse-cmouse2 (event)
  "Sets the point at the mouse location, then highlights current residue."
  (interactive "@e")
  (mouse-set-point event)
  (pdb-select-residue))

(defun pdb-sub-mouse-cmmouse2 (event)
  "Sets the point at the mouse location, then highlights current chain."
  (interactive "@e")
  (mouse-set-point event)
  (pdb-select-chain ""))

;;Web connection

(defun pdb--http-body ()
  "Return the body of the HTTP response in the current buffer."
  (save-excursion
    (goto-char (point-min))
    (if (re-search-forward (rx (optional "\r") "\n" (optional "\r") "\n") nil t)
        (buffer-substring-no-properties (point) (point-max))
      (buffer-substring-no-properties (point-min) (point-max)))))

(defun pdb--download-pdb-callback (status target file-name)
  "Handle asynchronous PDB download STATUS into TARGET buffer.
FILE-NAME is assigned as the target buffer file name."
  (let* ((url-buffer (current-buffer))
         (ok (and (not (plist-member status :error))
                  (pdb--http-response-ok-p)))
         (body (when ok (pdb--http-body))))
    (if ok
        (progn
          (when (buffer-live-p target)
            (with-current-buffer target
              (let ((inhibit-read-only t))
                (erase-buffer)
                (insert body))
              (setq buffer-file-name file-name)
              (pdb-mode))
            (pop-to-buffer target))
          (message "Coords for PDB entry downloaded from RCSB"))
      (let ((reason
             (if (plist-member status :error)
                 (format "%S" (plist-get status :error))
               (pdb--http-status-line))))
        (when (buffer-live-p target)
          (with-current-buffer target
            (let ((inhibit-read-only t))
              (erase-buffer)
              (insert (format "ERROR[PDB]: PDB download failed: %s\n"
                              reason))))
          (pop-to-buffer target))
        (message "ERROR[PDB]: PDB download failed: %s" reason)))
    (when (buffer-live-p url-buffer)
      (kill-buffer url-buffer))))

(defun pdb-new-pdb (id)
  "Download a PDB entry from RCSB into a new buffer asynchronously."
  (interactive "sPDB ID (4 characters): ")
  (goto-char (line-beginning-position))
  (let* ((id (string-trim id))
         (code (downcase id)))
    (unless (and (= (length code) 4)
                 (string-match-p
                  (rx bos (one-or-more (any "a-z0-9")) eos)
                  code))
      (user-error
       "ERROR[PDB]: PDB ID must be 4 alphanumeric characters"))
    (let* ((view-read-only nil)
           (buf (get-buffer-create (upcase code))))
      (when (buffer-modified-p buf)
        (user-error
         "ERROR[PDB]: Buffer %s is modified; save or kill it first"
         (upcase code)))
      (with-current-buffer buf
        (erase-buffer))
      (message (concat "Obtaining coordinates for " code " from PDB ..."))
      (require 'url)
      (url-retrieve
       (concat "https://files.rcsb.org/download/" code ".pdb")
       #'pdb--download-pdb-callback
       (list buf (concat code ".pdb"))
       t t))))

(declare-function pdb-tools-dispatch "pdb-tools-transient" nil)

(defun pdb-tools ()
  "Display the optional `pdb-tools' transient menu."
  (interactive)
  (unless (featurep 'pdb-tools-transient)
    (let* ((source (or (symbol-file 'pdb-mode 'defun)
                       buffer-file-name
                       load-file-name))
           (dir (if source
                    (file-name-directory source)
                  (file-name-directory
                   (or (locate-library "pdb-mode")
                       default-directory))))
           (file (expand-file-name "pdb-tools-transient.el" dir)))
      (if (file-readable-p file)
          (load file nil nil t)
        (require 'pdb-tools-transient nil nil))))
  (call-interactively #'pdb-tools-dispatch))


(defun pdb-view  (b e)
  "Display selected atoms in PyMOL."
  (interactive "r" )
  (let ((procname (get-buffer-process "*PYMOL*")))
    ;; Terminate previous PyMOL buffer, process etc
    (if procname
        (progn
          (set-process-sentinel procname nil)
          (pdb-view-sentinel procname nil))))
  (pdb-sub-defineregion b e)
  (pdb-sub-markregion)
  (let ((procname)
        (bufname "*PYMOL*")
        (temp-file (make-temp-file "pdb-pymol-" nil ".pdb")))
    (unwind-protect
        (progn
          (write-region pdb-start-user-region
                        pdb-end-user-region
                        temp-file)
          (setq procname
                (start-process "PYMOL" bufname
                               pdb-pymol-executable temp-file))
          (process-put procname 'pdb-view-temp-file temp-file)
          (set-process-sentinel procname #'pdb-view-sentinel))
      (unless procname
        (when (file-exists-p temp-file)
          (delete-file temp-file))))))

;; Process sentinels
(defun pdb-view-sentinel (process string)
  "Process the results from the view connection."
  (let ((temp-file (process-get process 'pdb-view-temp-file)))
    (when (and temp-file (file-exists-p temp-file))
      (delete-file temp-file)))
  (let ((buffer (process-buffer process)))
    (when (buffer-live-p buffer)
      (delete-windows-on buffer)
      (kill-buffer buffer)))
  (message (concat "PyMOL session " string)))


;;;###autoload
(define-derived-mode pdb-mode nil "PDB"
  "PDB mode is set up to do a few useful things to PDB files.

Other programs (MOLEMAN and PDBSET etc) do all this and more,
but not within an editor.

pdb-mode commands can be accessed from the menu bar PDB or
from the minibuffer (M-x pdb SPACE gives you a list of commands).

Some mouse/key bindings aid PDB file navigation:
C-middlemouse selects residue where button clicked.
M-p and M-n jump to the previous/next residue.
C-M-p and C-M-n jump to the previous/next chain.
C-c C-f toggles folding of the section at point.
C-c C-v validates the buffer; Flymake validation is controlled by
`pdb-enable-flymake'."
  :group 'pdb
  :keymap pdb-mode-map
  :syntax-table pdb-mode-syntax-table

  (setq-local kill-whole-line t)

  ;; Customize tabbing to match PDB definition - David Love
  (setq-local indent-line-function 'tab-to-tab-stop)
  (setq-local tab-stop-list
              '(;; ATOM
	            6 ;; serial no.
	            11 ;; Chemical symbol
	            14 ;; Remoteness indicator
	            15 ;; Branch designator
	            16 ;; Alternate location indicator
	            17 ;; Residue name
	            20 ;; Reserved
	            21 ;; Chain identifier
	            22 ;; Residue sequence number
	            26 ;; Code for inserting residue
	            27 ;; Reserved
	            30 ;; X
	            38 ;; Y
	            46 ;; Z
	            54 ;; Pdb-Occupancy
	            60 ;; Isotropic B-factor
	            66 ;; Reserved
	            72 ;; Segment identifier
	            76 ;; Element symbol
	            78 ;; Charge on atom
	            80))

  ;; Comment and word syntax
  (setq-local comment-start "REMARK ")
  (setq-local comment-end "")
  (setq-local comment-start-skip
              (rx bol "REMARK" (zero-or-more (any " \t"))))
  (when (boundp 'comment-start-line-regexp)
    (set (make-local-variable 'comment-start-line-regexp)
         (rx bol "REMARK" (zero-or-more (any " \t")))))
  (setq-local syntax-propertize-function #'pdb--syntax-propertize)

  ;; Get font-lock to work
  (setq-local font-lock-extra-managed-props '(help-echo))
  (setq-local font-lock-defaults
              '(pdb-font-lock-keywords t nil
                                       ((?_ . "w") (?- . "w"))))
  (setq-local jit-lock-chunk-size pdb-font-lock-chunk-size)
  (setq-local imenu-create-index-function #'pdb--imenu-index)
  (when pdb-enable-electric-pairs
    (setq-local electric-pair-pairs
                (cons '(?' . ?')
                      (default-value 'electric-pair-pairs)))
    (setq-local electric-pair-text-pairs
                (cons '(?' . ?')
                      (default-value 'electric-pair-text-pairs)))
    (electric-pair-local-mode 1))
  (when pdb-enable-flymake
    (add-hook 'flymake-diagnostic-functions
              #'pdb--flymake-backend nil t)
    (flymake-mode 1)))

(defun pdb--init-cryst1 ()
  "Initialize unit cell data from the CRYST1 record."
  (save-excursion
    (let ((limit
           (save-excursion
             (goto-char (point-min))
             (if (re-search-forward
                  pdb--re-atom-hetatm-anisou nil t)
                 (line-beginning-position)
               (point-max)))))
      (goto-char (point-min))
      (when (re-search-forward pdb--re-cryst1 limit t)
      (let* ((bol (line-beginning-position))
             (eol (line-end-position))
             (numeric (buffer-substring
                       (+ bol 6)
                       (min (+ bol 54) eol)))
             (tokens nil))
        (when (string-match
               (rx (any "0-9") (zero-or-more nonl) (any "0-9"))
               numeric)
          (setq tokens (split-string (match-string 0 numeric)))
          (when (>= (length tokens) 6)
            (let ((cell
                   (list
                    (string-to-number (nth 0 tokens))
                    (string-to-number (nth 1 tokens))
                    (string-to-number (nth 2 tokens))
                    (string-to-number (nth 3 tokens))
                    (string-to-number (nth 4 tokens))
                    (string-to-number (nth 5 tokens)))))
              (if (pdb--valid-cell-p cell)
                  (progn
                    (setq pdb-cell-local cell)
                    (when (eq (elt pdb-orth2frac-local 0) 0)
                      (pdb-sub-orth2frac)
                      (pdb-sub-frac2orth)))
                (message
                 "PDB mode: Ignoring invalid CRYST1 unit cell")))))
        (when (> eol (+ bol 55))
          (setq pdb-spacegroup-local
                (string-trim
                 (buffer-substring
                  (+ bol 55)
                  (min (+ bol 66) eol))))))))))

(add-hook 'pdb-mode-hook #'pdb--init-cryst1)

(provide 'pdb-mode)
;; pdb-mode.el ends here
