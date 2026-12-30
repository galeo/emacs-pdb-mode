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
- 创建氨基酸和 DNA 碱基模板，并从 RCSB 通过 HTTPS 下载 PDB 条目。
- 可选的 `pdb-tools` transient 菜单（`C-c C-p`），覆盖重编号、选择/删除、
  tidy/sort、报告、下载、转换、拆分以及多文件操作。
- 可选的 `pdb-view` 命令，将选中原子发送到 PyMOL 查看。
- 字体高亮使用 lazy JIT fontification；chunk 大小可通过
  `pdb-font-lock-chunk-size` 自定义。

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
`PDB` 菜单时才加载。`pdb-tools` 仍会在首次执行 `C-c C-p` 或
`M-x pdb-tools` 时按需加载。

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
```

可用 `M-x list-colors-display` 查看可用颜色名。
`pdb-font-lock-chunk-size` 控制 lazy fontification 的 chunk 大小，默认
1500 个字符。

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
