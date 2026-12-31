# emacs-pdb-mode

`pdb-mode` 是一个 GNU Emacs 主模式（major mode），用于原地编辑 Protein Data
Bank（PDB）格式的坐标文件。它直接操作 buffer 文本，因此选区、mark 和 Emacs
undo 都可正常使用。该模式还支持可选的外部 `pdb-tools` 集成以及 PyMOL
外部查看器。

- 需要 GNU Emacs 28.1 或更高版本。
- English documentation: [README.md](README.md)

原项目页面：
<https://crystal.scb.uwa.edu.au/charlie/software/pdb-mode/>

## 功能

- 选择当前链/残基或链/残基区间，并在残基、链之间跳转。
- 编辑 PDB 字段：原子名、可变构象、残基类型、链 ID、SEGID、残基编号、
  占有率（occupancy）和 B 因子。
- 在保留 N/CA/C/O 骨架的前提下突变残基，并支持原子编号、水分子编号重排。
- 坐标变换：平移正交/分数坐标向量、缩放坐标或 B 因子、使用 3x3 矩阵或
  Euler 三元组旋转、基于 CRYST1 晶胞数据的分数/正交坐标互换。
- 记录清理：删除非蛋白原子、氢原子、HETATM 或非坐标记录；只保留 CA；
  ATOM/HETATM 互换；转换为 poly-ALA/GLY；在文件末尾添加 END。
- 创建氨基酸和核苷酸模板：DNA 使用 DA/DC/DG/DT，RNA 使用 A/C/G/U，
  支持现代 prime 原子名、DNA/RNA 序列命令，以及可选的 5' 磷酸控制
  （`pdb-nucleotide-5prime-phosphate`）。默认序列首端为无 5' 磷酸，
  末端保留 O3' 羟基。
- 从 RCSB 通过 HTTPS 下载 PDB 条目。
- 可选的 `pdb-tools` transient 菜单（`C-c C-p`），覆盖重编号、选择/删除、
  tidy/sort、报告、下载、转换、拆分以及多文件操作。
- 可选的 `pdb-view` 命令，将选中原子发送到 PyMOL 查看。
- 丰富的语法高亮：按 header/primary/heterogen/secondary/connectivity/
  crystallographic/coordinate/bookkeeping 分类的记录名、REMARK 编号、
  TER/MODEL 字段、原子字段（序号、名称、残基、链、坐标、占有率、
  B 因子、元素、电荷）、残基类别和数值元数据。
- 鼠标悬浮提示：记录名描述、ATOM/HETATM 字段（列号与值）、残基类别，
  以及 REMARK 2/3/465/500 的解析信息。
- Flymake 校验（默认通过 `pdb-enable-flymake` 开启）：缺失残基、
  结构/实验 REMARK、MODEL/ENDMDL 不匹配、HEADER/END 记录和过短的
  ATOM/HETATM 记录；`pdb-validate-file` 在独立 buffer 中列出问题。
- 分段折叠（`pdb-fold-toggle`、`pdb-fold-all`、`pdb-unfold-all`）
  与层级化 Imenu 索引：Model -> Chain -> Residue -> Atom，以及
  Header、Helix、Sheet 条目。
- 插入 PDB 记录模板（`pdb-insert-template`、`C-c C-i`）：HEADER、
  TITLE、COMPND、SOURCE、ATOM、HETATM、MODEL/ENDMDL、HELIX、SHEET、
  SSBOND、CRYST1、CONECT、TER、END 和 REMARK；插入后选中第一个可编辑
  字段。
- 外观命令：`pdb-configure-residue-colors`、
  `pdb-configure-field-colors`、`pdb-toggle-face-bold`、
  `pdb-reset-colors` 和 `pdb-toggle-highlighting`；颜色可使用
  `#RRGGBB` 或 Emacs 颜色名。
- 编辑语法：`REMARK` 行按注释处理，支持 `comment-dwim`；`-` 和 `_`
  作为 word constituent；`pdb-enable-electric-pairs` 可自动配对
  `[]`、`()`、`""` 和 `''`。
- 加载时自动把 `.pdb`、`*.pdb.*` 和 `#*.pdb.*#` 文件名关联到
  `pdb-mode`，并加入 `auto-mode-alist`。

## 安装

```elisp
(add-to-list 'load-path "~/.emacs.d/plugins/pdb-mode")
(autoload 'pdb-mode "pdb-mode" nil t)
(add-to-list 'auto-mode-alist '("\\.pdb\\'" . pdb-mode))
(setq pdb-pymol-executable "/usr/bin/pymol")
```

`pdb-pymol-executable` 可以是命令名或 PyMOL 可执行文件的完整路径；如果
`pymol` 已在 `exec-path` 中，直接写命令名即可。`pdb-new-pdb` 从
`https://files.rcsb.org/` 下载，需要网络访问和四位字母数字组成的 PDB ID。

### 使用 `use-package`

```elisp
(use-package pdb-mode
  :load-path "~/.emacs.d/plugins/pdb-mode"
  :mode "\\.pdb\\'"
  :config
  (setq pdb-pymol-executable "/usr/bin/pymol")
  ;; 可选：pdb-tools 无法自动找到时显式指定。
  (setq pdb-tools-directory "/path/to/pdb-tools/bin"))
```

该配置会把 `.pdb` 文件关联到 `pdb-mode`，并延迟到打开 PDB 文件或使用
`PDB` 菜单时才加载。加载 `pdb-mode` 时会自动把 `.pdb`、`*.pdb.*` 和
`#*.pdb.*#` 关联加入 `auto-mode-alist`。`pdb-tools` 仍会在首次执行
`C-c C-p` 或 `M-x pdb-tools` 时按需加载。

## 快捷键

| 按键 | 命令 |
|---|---|
| `M-n` | 下一个残基 |
| `M-p` | 上一个残基 |
| `C-M-n` | 下一条链 |
| `C-M-p` | 上一条链 |
| `C-<down-mouse-2>` | 选择鼠标点击的残基 |
| `C-M-<down-mouse-2>` | 选择鼠标点击的链 |
| `C-c C-p` | 打开 `pdb-tools` transient 菜单 |
| `C-c C-f` | 折叠/展开光标处的 PDB 分段 |
| `C-c C-v` | 校验当前 PDB buffer |
| `C-c C-i` | 插入 PDB 记录模板 |
| `TAB` / `C-TAB` | 跳到下一个 PDB tab stop |

`PDB` 菜单在 `Select`、`Navigate`、`Change Values`、`Increment Values`、
`Renumber`、`Tidy Up`、`New` 和 `Miscellaneous` 下提供相同命令。

## 可选的 pdb-tools 集成

需要单独安装外部 `pdb-tools` 命令行套件，例如 `pip install pdb-tools`。
默认会从 `exec-path`、当前 Conda 环境（`CONDA_PREFIX`）和按名称排序的
Conda 环境 `bin` 目录寻找可执行文件；也可
显式设置目录：

```elisp
(setq pdb-tools-directory "/path/to/bin")
```

在 PDB buffer 中，`C-c C-p` 或 `M-x pdb-tools` 打开 transient 菜单，包含：

- **Renumber / Rename**：`pdb_reres`、`pdb_reatom`、`pdb_shiftres`、链/段、
  占有率、B 因子、元素赋值、插入码和 HETATM 唯一命名。
- **Select / Delete**：链、残基区间、原子/残基名、元素、HETATM、可变构象、
  模型和段筛选。
- **Tidy / Sort / Report**：`pdb_tidy`、`pdb_sort`、`pdb_keepcoord`、
  `pdb_validate`、`pdb_wc`、`pdb_gap` 和 `pdb_tofasta`。
- **Multi-file / Output**：`pdb_merge`、`pdb_intersect`、`pdb_mkensemble`、
  `pdb_splitchain`、`pdb_splitmodel`、`pdb_splitseg`、`pdb_tocif`、
  `pdb_fromcif`、`pdb_fetch` 和 `pdb_head`。

编辑命令作用于 active region；无活动区域时作用于整个 buffer。报告类命令把
输出显示在 `*pdb-tools: ...*` buffer。多文件操作会提示选择第二个文件，并用
结果替换当前区域/buffer；拆分操作会提示选择输出目录并在其中写文件。该集成
仅调用外部可执行文件，不重新分发 `pdb-tools` 源码；`pdb-tools` 本身使用
Apache-2.0 许可证。

部分 pdb-tools 操作与原生命令重叠（重编号、选择、tidy、占有率/B 因子
编辑）。单 buffer 交互编辑优先使用 `pdb-mode` 原生命令；批量筛选、报告、
转换和多文件操作用 pdb-tools。

## 自定义

可直接设置 face，例如：

```elisp
(set-face-attribute 'pdb-key1-face nil :background "dim gray")
(set-face-attribute 'pdb-comment-face nil
                    :foreground "dark gray")
(set-face-attribute 'pdb-residue-acidic-face nil
                    :foreground "red")
```

`pdb-key1-face` 通过 `pdb-coordinate-face` 控制坐标列；
`pdb-comment-face` 控制注释和元数据。其它 face 包括
`pdb-record-face`、`pdb-atom-name-face`、
`pdb-residue-acidic-face` 至 `pdb-residue-other-face`、
`pdb-occupancy-face` 和 `pdb-bfactor-face`。记录类别 face 包括
`pdb-header-face`、`pdb-primary-face`、`pdb-heterogen-face`、
`pdb-secondary-face`、`pdb-connectivity-annotation-face`、
`pdb-crystallographic-face`、`pdb-coordinate-record-face`、
`pdb-connectivity-face`、`pdb-bookkeeping-face`；
`pdb-model-number-face` 控制 MODEL/ENDMDL 编号。

可用 `M-x list-colors-display` 查看可用颜色名。
`pdb-font-lock-chunk-size` 控制 lazy fontification 的 chunk 大小，默认
1500 个字符。将 `pdb-enable-flymake` 或 `pdb-enable-electric-pairs` 设为
nil 可关闭自动 Flymake 校验或括号/引号自动配对。

## 限制

- 本模式编辑 PDB 格式文本，不实现 mmCIF 编辑；`pdb_tocif` 和
  `pdb_fromcif` 可通过外部 pdb-tools 进行可选转换。
- `pdb-view` 需要外部 PyMOL 可执行文件，并创建名为 `*PYMOL*`
  的进程 buffer。
- 网络下载错误显示在 Emacs message area；PDB 下载器期待 RCSB 返回 HTTP 2xx
  响应。
- pdb-tools 集成是可选项，依赖单独安装的可执行文件。

## 致谢与许可

原版 pdb-mode 由 Charlie Bond 和 David Love 编写。当前 fork 包含后续维护者
（包括 Yuwei Tian）的重构和补充。本文件以 GNU General Public License
version 2 or later 分发，详见 `LICENSE`。

原上游 fork 可与 `rna-tools` 一起使用：
<https://github.com/mmagnus/emacs-pdb-mode>。
