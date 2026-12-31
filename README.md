# emacs-pdb-mode

`pdb-mode` is a GNU Emacs major mode for editing Protein Data Bank (PDB)
formatted coordinate files in place.  It works directly on buffer text,
so selection, marks, and Emacs undo remain available.  The mode also
supports optional integration with the external `pdb-tools` suite and
with the external PyMOL viewer.

- Requires GNU Emacs 28.1 or newer.
- Chinese documentation: [README.zh-CN.md](README.zh-CN.md)

Original project page:
<https://crystal.scb.uwa.edu.au/charlie/software/pdb-mode/>

## Features

- Select current chain/residue or a chain/residue zone and navigate
  between residues and chains.
- Edit PDB fields: atom name, alternate conformation, residue type,
  chain ID, SEGID, residue number, occupancy, and B-factor.
- Mutate a residue while preserving the N/CA/C/O frame, and renumber
  atoms or water residues.
- Transform coordinates: translate orthogonal/fractional vectors,
  scale coordinates or B-factors, rotate by a 3x3 matrix or Euler
  triplet, and convert between fractional and orthogonal coordinates
  using CRYST1 unit-cell data.
- Tidy records: remove non-protein atoms, hydrogens, HETATM, or
  non-coordinate records; keep C-alpha atoms only; convert ATOM/HETATM;
  convert to poly-ALA/GLY; add an END record.
- Create amino-acid and nucleotide templates: DNA DA/DC/DG/DT,
  RNA A/C/G/U, modern prime atom names, DNA/RNA sequence commands,
  and optional 5'-phosphate control
  (`pdb-nucleotide-5prime-phosphate`).  Inserted sequences start
  with an unphosphorylated 5' end by default and end with O3'
  hydroxyl.
- Download PDB entries from RCSB over HTTPS.
- Optional `pdb-tools` transient menu (`C-c C-p`) covering
  renumbering, selection/deletion, tidy/sort, reports, downloads,
  conversion, splitting, and multi-file operations.
- Optional `pdb-view` command for displaying selected atoms in
  PyMOL.
- Rich syntax highlighting for categorized record names (header,
  primary, heterogen, secondary, connectivity, crystallographic,
  coordinate, bookkeeping), REMARK numbers, TER/MODEL fields, atom
  fields (serial, name, residue, chain, coordinates, occupancy,
  B-factor, element, charge), residue classes, and numeric metadata.
- Hover tooltips on record names, ATOM/HETATM fields, residue classes,
  and REMARK 2/3/465/500 metadata.
- Flymake validation (enabled by default via `pdb-enable-flymake`)
  for missing residues, structural/experimental REMARKs,
  MODEL/ENDMDL mismatches, HEADER/END records, and short ATOM/HETATM
  records; `pdb-validate-file` lists issues in a separate buffer.
- Section folding (`pdb-fold-toggle`, `pdb-fold-all`,
  `pdb-unfold-all`) and a hierarchical Imenu index mapping
  Model -> Chain -> Residue -> Atom, plus Header, Helix, and Sheet
  entries.
- Insert PDB record templates (`pdb-insert-template`, `C-c C-i`) for
  HEADER, TITLE, COMPND, SOURCE, ATOM, HETATM, MODEL/ENDMDL, HELIX,
  SHEET, SSBOND, CRYST1, CONECT, TER, END, and REMARK; insertion
  selects the first editable field.
- Appearance commands: `pdb-configure-residue-colors`,
  `pdb-configure-field-colors`, `pdb-toggle-face-bold`,
  `pdb-reset-colors`, and `pdb-toggle-highlighting`; colors accept
  `#RRGGBB` or Emacs color names.
- Editing syntax: `REMARK` lines are comments for `comment-dwim`;
  `-` and `_` are word constituents for residue/atom fields; and
  `pdb-enable-electric-pairs` enables automatic `[]`, `()`, `""`,
  and `''` pairing.
- Automatic filename association for `.pdb`, `*.pdb.*`, and
  `#*.pdb.*#`; `auto-mode-alist` entries are added when the mode
  loads.

## Installation

```elisp
(add-to-list 'load-path "~/.emacs.d/plugins/pdb-mode")
(autoload 'pdb-mode "pdb-mode" nil t)
(add-to-list 'auto-mode-alist '("\\.pdb\\'" . pdb-mode))
(setq pdb-pymol-executable "/usr/bin/pymol")
```

`pdb-pymol-executable` may be a bare command name or a full path to PyMOL.
A bare `pymol` command is sufficient when it is in `exec-path`.
`pdb-new-pdb` downloads from `https://files.rcsb.org/` and requires
network access and a four-character alphanumeric PDB ID.

### Using `use-package`

```elisp
(use-package pdb-mode
  :load-path "~/.emacs.d/plugins/pdb-mode"
  :mode "\\.pdb\\'"
  :config
  (setq pdb-pymol-executable "/usr/bin/pymol")
  ;; Optional: set when pdb-tools is not found automatically.
  (setq pdb-tools-directory "/path/to/pdb-tools/bin"))
```

This registers `pdb-mode` for `.pdb` files and defers loading until a
PDB file or the `PDB` menu is used.  Loading `pdb-mode` automatically
adds `.pdb`, `*.pdb.*`, and `#*.pdb.*#` associations to
`auto-mode-alist`.  `pdb-tools` is still loaded lazily when `C-c C-p`
or `M-x pdb-tools` is first invoked.

## Key bindings

| Key | Command |
|---|---|
| `M-n` | Next residue |
| `M-p` | Previous residue |
| `C-M-n` | Next chain |
| `C-M-p` | Previous chain |
| `C-<down-mouse-2>` | Select clicked residue |
| `C-M-<down-mouse-2>` | Select clicked chain |
| `C-c C-p` | Open the `pdb-tools` transient menu |
| `C-c C-f` | Toggle folding of the PDB section at point |
| `C-c C-v` | Validate the current PDB buffer |
| `C-c C-i` | Insert a PDB record template |
| `TAB` / `C-TAB` | Move to the next PDB tab stop |

The `PDB` menu exposes the same commands under `Select`, `Navigate`,
`Change Values`, `Increment Values`, `Renumber`, `Tidy Up`, `New`,
and `Miscellaneous`.

## Optional pdb-tools integration

Install the external `pdb-tools` command-line suite separately, for
example with `pip install pdb-tools`.  By default the integration
searches `exec-path`, the active Conda environment (`CONDA_PREFIX`), and
sorted Conda environment `bin` directories.
Set an explicit directory when needed:

```elisp
(setq pdb-tools-directory "/path/to/bin")
```

Inside a PDB buffer, `C-c C-p` or `M-x pdb-tools` opens a transient
menu with these groups:

- **Renumber / Rename**: `pdb_reres`, `pdb_reatom`, `pdb_shiftres`,
  chains, segments, occupancies, B-factors, element assignment,
  insertion codes, and unique HETATM names.
- **Select / Delete**: chains, residue ranges, atom/residue names,
  elements, HETATM records, alternate locations, models, and segments.
- **Tidy / Sort / Report**: `pdb_tidy`, `pdb_sort`, `pdb_keepcoord`,
  `pdb_validate`, `pdb_wc`, `pdb_gap`, and `pdb_tofasta`.
- **Multi-file / Output**: `pdb_merge`, `pdb_intersect`,
  `pdb_mkensemble`, `pdb_splitchain`, `pdb_splitmodel`,
  `pdb_splitseg`, `pdb_tocif`, `pdb_fromcif`, `pdb_fetch`, and
  `pdb_head`.

Editing commands apply to the active region, or to the whole buffer
when no region is active.  Report commands display output in a
`*pdb-tools: ...*` buffer.  Multi-file actions prompt for a second
file and replace the current region/buffer with the result; split
actions prompt for an output directory and write files there.  The
integration invokes external executables and does not redistribute
`pdb-tools` source code.  `pdb-tools` itself is licensed Apache-2.0.

Several pdb-tools actions overlap native `pdb-mode` commands, such as
renumbering, selections, tidy operations, and occupancy/B-factor edits.
Prefer native commands for interactive edits in one buffer; use
pdb-tools for bulk filters, reports, conversions, and multi-file
operations.

## Customization

Faces can be customized directly, for example:

```elisp
(set-face-attribute 'pdb-key1-face nil :background "dim gray")
(set-face-attribute 'pdb-comment-face nil
                    :foreground "dark gray")
(set-face-attribute 'pdb-residue-acidic-face nil
                    :foreground "red")
```

`pdb-key1-face` themes coordinate columns through
`pdb-coordinate-face`; `pdb-comment-face` themes comments and metadata.
Other faces include `pdb-record-face`, `pdb-atom-name-face`,
`pdb-residue-acidic-face` through `pdb-residue-other-face`,
`pdb-occupancy-face`, and `pdb-bfactor-face`.  Record-category faces
are `pdb-header-face`, `pdb-primary-face`, `pdb-heterogen-face`,
`pdb-secondary-face`, `pdb-connectivity-annotation-face`,
`pdb-crystallographic-face`, `pdb-coordinate-record-face`,
`pdb-connectivity-face`, and `pdb-bookkeeping-face`;
`pdb-model-number-face` styles MODEL/ENDMDL numbers.

Use `M-x list-colors-display` to inspect available color names.
`pdb-font-lock-chunk-size` controls the lazy fontification chunk size
(default 1500 characters).  Set `pdb-enable-flymake` or
`pdb-enable-electric-pairs` to nil to disable Flymake validation or
automatic bracket/quote pairing.

## Limitations

- The mode edits PDB format text; mmCIF editing is not implemented.
  `pdb_tocif` and `pdb_fromcif` provide optional conversions through
  the external pdb-tools suite.
- `pdb-view` needs an external PyMOL executable and opens a
  process buffer named `*PYMOL*`.
- Network download errors are reported in the Emacs message area; the
  PDB downloader expects RCSB to return an HTTP 2xx response.
- pdb-tools integration is optional and relies on separately installed
  executables.

## Credits and license

The original pdb-mode was written by Charlie Bond and David Love.
The current fork includes refactoring and additions contributed by
later maintainers, including Yuwei Tian.  This file is distributed
under the GNU General Public License, version 2 or later; see
`LICENSE` for details.

The upstream fork can be used alongside `rna-tools`; see
<https://github.com/mmagnus/emacs-pdb-mode> and
<http://rna-tools.readthedocs.io/en/latest/emacs.html>.
