;;; pdb-tools-transient.el --- pdb-tools integration -*- lexical-binding: t; -*-

;; This file is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation; either version 2, or (at your option)
;; any later version.

;;; Commentary:

;; Optional integration for the external `pdb-tools' command-line suite.
;; This file does not redistribute pdb-tools itself; it invokes installed
;; pdb-tools executables through subprocesses.  By default commands apply
;; to the active region, or to the whole PDB buffer when there is no
;; active region.

;;; Code:

(require 'transient)

(defcustom pdb-tools-directory nil
  "Directory containing the installed pdb-tools executables.
When nil, search `exec-path' and Conda environment bin directories."
  :type '(choice (const :tag "Auto-detect" nil) directory)
  :group 'pdb)

(defun pdb-tools--find-executable (script)
  "Return the absolute path of pdb-tools executable SCRIPT, or nil."
  (or (when pdb-tools-directory
        (let ((path (expand-file-name script pdb-tools-directory)))
          (and (file-executable-p path) path)))
      (executable-find script)
      (let ((found nil))
        (dolist (dir (append
                      (file-expand-wildcards "~/.conda/envs/*/bin")
                      (file-expand-wildcards "~/miniconda3/envs/*/bin")
                      (file-expand-wildcards "~/anaconda3/envs/*/bin")))
          (let ((path (expand-file-name script dir)))
            (when (and (not found) (file-executable-p path))
              (setq found path))))
        found)))

(defun pdb-tools--region-bounds ()
  "Return (START . END) for the active region or whole buffer."
  (if (use-region-p)
      (cons (region-beginning) (region-end))
    (cons (point-min) (point-max))))

(defun pdb-tools--read-required (prompt)
  "Read a non-empty string with PROMPT."
  (let ((value (read-string prompt)))
    (if (equal value "")
        (user-error "ERROR[PDB]: A value is required")
      value)))

(defun pdb-tools--option (value)
  "Return a pdb-tools command-line option for VALUE."
  (concat "-" value))

(defun pdb-tools--run (script args &optional report)
  "Run pdb-tools SCRIPT with ARGS on the active region or whole buffer.
When REPORT is non-nil, display the command output in a separate buffer
instead of replacing the input text.  Return the process exit status."
  (let ((exe (pdb-tools--find-executable script)))
    (unless exe
      (user-error "ERROR[PDB]: pdb-tools executable not found: %s" script))
    (let* ((bounds (pdb-tools--region-bounds))
           (beg (car bounds))
           (end (cdr bounds))
           (out-buf (generate-new-buffer " *pdb-tools-output*"))
           (err-file (make-temp-file "pdb-tools-err-"))
           (status nil))
      (unwind-protect
          (progn
            (setq status
                  (apply #'call-process-region
                         beg end exe nil
                         (list (buffer-name out-buf) err-file)
                         nil args))
            (let ((stdout (with-current-buffer out-buf
                            (buffer-string)))
                  (stderr
                   (when (file-exists-p err-file)
                     (with-temp-buffer
                       (insert-file-contents err-file)
                       (buffer-string)))))
              (if report
                  (let ((out (get-buffer-create
                              (format "*pdb-tools: %s*" script))))
                    (with-current-buffer out
                      (let ((inhibit-read-only t))
                        (erase-buffer)
                        (insert stdout)
                        (unless (equal stderr "")
                          (insert stderr))
                        (goto-char (point-min))))
                    (pop-to-buffer out))
                (if (and (integerp status) (zerop status))
                    (progn
                      (undo-boundary)
                      (goto-char beg)
                      (delete-region beg end)
                      (insert stdout)
                      (undo-boundary)
                      (goto-char (+ beg (length stdout)))
                      (set-mark beg)
                      (when (fboundp 'pdb--activate-region)
                        (pdb--activate-region))
                      (message "pdb-tools %s: done" script))
                  (let ((err (and stderr (string-trim stderr))))
                    (if (and err (not (equal err "")))
                        (user-error
                         "ERROR[PDB]: pdb-tools %s failed: %s" script err)
                      (user-error
                       "ERROR[PDB]: pdb-tools %s failed: %S" script status))))))
            status)
        (when (buffer-live-p out-buf)
          (kill-buffer out-buf))
        (when (file-exists-p err-file)
          (delete-file err-file))))))

;;; Renumber / rename commands

(defun pdb-tools-reres (start)
  "Renumber residues with `pdb_reres' starting at START."
  (interactive (list (read-number "Start residue number: " 1)))
  (pdb-tools--run "pdb_reres" (list (format "-%d" start))))

(defun pdb-tools-reatom (start)
  "Renumber atoms with `pdb_reatom' starting at START."
  (interactive (list (read-number "Start atom serial: " 1)))
  (pdb-tools--run "pdb_reatom" (list (format "-%d" start))))

(defun pdb-tools-shiftres (delta)
  "Shift residue numbers by DELTA with `pdb_shiftres'."
  (interactive (list (read-number "Residue number shift: " 0)))
  (pdb-tools--run "pdb_shiftres" (list (format "-%d" delta))))

(defun pdb-tools-chain (chain)
  "Set chain IDs to CHAIN with `pdb_chain'."
  (interactive
   (list (let ((value (read-string "Chain ID (empty for blank): ")))
           (if (equal value "") nil value))))
  (pdb-tools--run "pdb_chain" (when chain (list (pdb-tools--option chain)))))

(defun pdb-tools-rplchain (replacement)
  "Replace chain IDs FROM:TO with `pdb_rplchain'."
  (interactive
   (list (pdb-tools--read-required "Chain replacement (FROM:TO): ")))
  (pdb-tools--run "pdb_rplchain"
                  (list (pdb-tools--option replacement))))

(defun pdb-tools-rplresname (replacement)
  "Replace residue names FROM:TO with `pdb_rplresname'."
  (interactive
   (list (pdb-tools--read-required "Residue replacement (FROM:TO): ")))
  (pdb-tools--run "pdb_rplresname"
                  (list (pdb-tools--option replacement))))

(defun pdb-tools-seg (segment)
  "Set segment IDs to SEGMENT with `pdb_seg'."
  (interactive
   (list (let ((value (read-string "Segment ID (empty for blank): ")))
           (if (equal value "") nil value))))
  (pdb-tools--run "pdb_seg" (when segment (list (pdb-tools--option segment)))))

(defun pdb-tools-occ (occupancy)
  "Set occupancies to OCCUPANCY with `pdb_occ'."
  (interactive
   (list (pdb-tools--read-required "Occupancy value: ")))
  (pdb-tools--run "pdb_occ" (list (pdb-tools--option occupancy))))

(defun pdb-tools-bfactor (bfactor)
  "Set B-factors to BFACTOR with `pdb_b'."
  (interactive
   (list (pdb-tools--read-required "B-factor value: ")))
  (pdb-tools--run "pdb_b" (list (pdb-tools--option bfactor))))

(defun pdb-tools-element ()
  "Assign elements from atom names with `pdb_element'."
  (interactive)
  (pdb-tools--run "pdb_element" nil))

(defun pdb-tools-chainbows ()
  "Renumber chain IDs by TER records with `pdb_chainbows'."
  (interactive)
  (pdb-tools--run "pdb_chainbows" nil))

(defun pdb-tools-chainxseg ()
  "Swap segment and chain IDs with `pdb_chainxseg'."
  (interactive)
  (pdb-tools--run "pdb_chainxseg" nil))

(defun pdb-tools-segxchain ()
  "Swap chain and segment IDs with `pdb_segxchain'."
  (interactive)
  (pdb-tools--run "pdb_segxchain" nil))

(defun pdb-tools-fixinsert (residues)
  "Remove insertion codes with `pdb_fixinsert'.
When RESIDUES is nil, fix all insertion codes."
  (interactive
   (list
    (let ((value
           (read-string
            (concat "Insertion-code residues (e.g. A9,B12, "
                    "empty for all): "))))
           (if (equal value "") nil value))))
  (pdb-tools--run "pdb_fixinsert"
                  (when residues (list (pdb-tools--option residues)))))

(defun pdb-tools-uniqname ()
  "Make HETATM atom names unique with `pdb_uniqname'."
  (interactive)
  (pdb-tools--run "pdb_uniqname" nil))

;;; Select / delete commands

(defun pdb-tools-selchain (chains)
  "Select CHAINS with `pdb_selchain'."
  (interactive
   (list (pdb-tools--read-required
          "Chain IDs (comma separated): ")))
  (pdb-tools--run "pdb_selchain"
                  (list (pdb-tools--option chains))))

(defun pdb-tools-delchain (chains)
  "Delete CHAINS with `pdb_delchain'."
  (interactive
   (list (pdb-tools--read-required
          "Chain IDs (comma separated): ")))
  (pdb-tools--run "pdb_delchain"
                  (list (pdb-tools--option chains))))

(defun pdb-tools-selres (range)
  "Select residue RANGE (e.g. 1:10) with `pdb_selres'."
  (interactive (list (pdb-tools--read-required "Residue range: ")))
  (pdb-tools--run "pdb_selres" (list (pdb-tools--option range))))

(defun pdb-tools-delres (range)
  "Delete residue RANGE (e.g. 1:10) with `pdb_delres'."
  (interactive (list (pdb-tools--read-required "Residue range: ")))
  (pdb-tools--run "pdb_delres" (list (pdb-tools--option range))))

(defun pdb-tools-selatom (atoms)
  "Select atom names ATOMS with `pdb_selatom'."
  (interactive
   (list (pdb-tools--read-required
          "Atom names (comma separated): ")))
  (pdb-tools--run "pdb_selatom" (list (pdb-tools--option atoms))))

(defun pdb-tools-selresname (names)
  "Select residue NAMES with `pdb_selresname'."
  (interactive
   (list (pdb-tools--read-required
          "Residue names (comma separated): ")))
  (pdb-tools--run "pdb_selresname" (list (pdb-tools--option names))))

(defun pdb-tools-delresname (names)
  "Delete residue NAMES with `pdb_delresname'."
  (interactive
   (list (pdb-tools--read-required
          "Residue names (comma separated): ")))
  (pdb-tools--run "pdb_delresname" (list (pdb-tools--option names))))

(defun pdb-tools-selelem (elements)
  "Select ELEMENTS with `pdb_selelem'."
  (interactive (list (pdb-tools--read-required "Elements (comma separated): ")))
  (pdb-tools--run "pdb_selelem" (list (pdb-tools--option elements))))

(defun pdb-tools-delelem (elements)
  "Delete ELEMENTS with `pdb_delelem'."
  (interactive (list (pdb-tools--read-required "Elements (comma separated): ")))
  (pdb-tools--run "pdb_delelem" (list (pdb-tools--option elements))))

(defun pdb-tools-selhetatm ()
  "Keep only HETATM records with `pdb_selhetatm'."
  (interactive)
  (pdb-tools--run "pdb_selhetatm" nil))

(defun pdb-tools-delhetatm ()
  "Remove HETATM records with `pdb_delhetatm'."
  (interactive)
  (pdb-tools--run "pdb_delhetatm" nil))

(defun pdb-tools-selaltloc (label)
  "Select alternate conformation LABEL with `pdb_selaltloc'.
If LABEL is nil, select the conformer with highest occupancy."
  (interactive
   (list
    (let ((value
           (read-string
            (concat "Altloc label (empty for highest "
                    "occupancy): "))))
           (if (equal value "") nil value))))
  (pdb-tools--run "pdb_selaltloc"
                  (when label (list (pdb-tools--option label)))))

(defun pdb-tools-selmodel (models)
  "Select MODEL IDs with `pdb_selmodel'."
  (interactive
   (list (pdb-tools--read-required
          "Model IDs (comma separated): ")))
  (pdb-tools--run "pdb_selmodel" (list (pdb-tools--option models))))

(defun pdb-tools-selseg (segments)
  "Select segment IDs SEGMENTS with `pdb_selseg'."
  (interactive
   (list (pdb-tools--read-required
          "Segment IDs (comma separated): ")))
  (pdb-tools--run "pdb_selseg" (list (pdb-tools--option segments))))

;;; Tidy / sort / report commands

(defun pdb-tools-tidy (strict)
  "Tidy PDB records with `pdb_tidy'.
When STRICT is non-nil, pass -strict to avoid adding TER records."
  (interactive
   (list (yes-or-no-p "Use strict mode (no TER at chain breaks)? ")))
  (pdb-tools--run "pdb_tidy" (when strict '("-strict"))))

(defun pdb-tools-sort ()
  "Sort PDB coordinate records with `pdb_sort'."
  (interactive)
  (pdb-tools--run "pdb_sort" nil))

(defun pdb-tools-keepcoord ()
  "Remove non-coordinate records with `pdb_keepcoord'."
  (interactive)
  (pdb-tools--run "pdb_keepcoord" nil))

(defun pdb-tools-validate ()
  "Validate PDB lines with `pdb_validate' and display the report."
  (interactive)
  (pdb-tools--run "pdb_validate" nil t)
  (message "pdb-tools validate finished"))

(defun pdb-tools-wc ()
  "Display a summary with `pdb_wc'."
  (interactive)
  (pdb-tools--run "pdb_wc" nil t)
  (message "pdb-tools wc finished"))

(defun pdb-tools-gap ()
  "Display protein gaps with `pdb_gap'."
  (interactive)
  (pdb-tools--run "pdb_gap" nil t)
  (message "pdb-tools gap finished"))

(defun pdb-tools-tofasta (multi)
  "Display FASTA sequence with `pdb_tofasta'.
When MULTI is non-nil, pass -multi."
  (interactive (list (yes-or-no-p "Split chains into separate records? ")))
  (pdb-tools--run "pdb_tofasta" (when multi '("-multi")) t)
  (message "pdb-tools tofasta finished"))

;;; Transient dispatch menu

(transient-define-prefix pdb-tools-dispatch ()
  "Run pdb-tools commands on the active region or whole PDB buffer."
  ["Renumber / Rename"
   ("r" "Renumber residues" pdb-tools-reres)
   ("a" "Renumber atoms" pdb-tools-reatom)
   ("s" "Shift residue numbers" pdb-tools-shiftres)
   ("c" "Set chain IDs" pdb-tools-chain)
   ("R" "Replace chain ID" pdb-tools-rplchain)
   ("N" "Replace residue name" pdb-tools-rplresname)
   ("g" "Set segment IDs" pdb-tools-seg)
   ("o" "Set occupancies" pdb-tools-occ)
   ("b" "Set B-factors" pdb-tools-bfactor)
   ("e" "Assign elements" pdb-tools-element)
   ("w" "Renumber chains by TER" pdb-tools-chainbows)
   ("x" "Swap chain/segment IDs" pdb-tools-chainxseg)
   ("y" "Swap segment/chain IDs" pdb-tools-segxchain)
   ("i" "Remove insertion codes" pdb-tools-fixinsert)
   ("u" "Unique HETATM atom names" pdb-tools-uniqname)]
  ["Select / Delete"
   ("C" "Select chains" pdb-tools-selchain)
   ("D" "Delete chains" pdb-tools-delchain)
   ("m" "Select residue ranges" pdb-tools-selres)
   ("M" "Delete residue ranges" pdb-tools-delres)
   ("t" "Select atom names" pdb-tools-selatom)
   ("n" "Select residue names" pdb-tools-selresname)
   ("Q" "Delete residue names" pdb-tools-delresname)
   ("j" "Select elements" pdb-tools-selelem)
   ("J" "Delete elements" pdb-tools-delelem)
   ("h" "Keep only HETATM" pdb-tools-selhetatm)
   ("H" "Remove HETATM" pdb-tools-delhetatm)
   ("A" "Select altloc" pdb-tools-selaltloc)
   ("z" "Select models" pdb-tools-selmodel)
   ("S" "Select segment IDs" pdb-tools-selseg)]
  ["Tidy / Sort / Report"
   ("T" "Tidy PDB" pdb-tools-tidy)
   ("O" "Sort records" pdb-tools-sort)
   ("p" "Keep coordinate records" pdb-tools-keepcoord)
   ("V" "Validate records" pdb-tools-validate)
   ("W" "Summary (wc)" pdb-tools-wc)
   ("G" "Find gaps" pdb-tools-gap)
   ("F" "Extract FASTA" pdb-tools-tofasta)])

(provide 'pdb-tools-transient)
;;; pdb-tools-transient.el ends here
