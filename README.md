# UrsaMajor · AI 图像鉴别器

> **大熊座（Ursa Major）**——GN-z11：红移 z ≈ 10.6，2016 年哈勃望远镜发现，曾长期保持最远星系纪录。

离线、CPU 运行的 AI 生成图像鉴别器。把图片交给 **CLIP ViT-L/14** 提取 1024 维特征，再用 Cozzolino 等人（CVPR 2024 研讨会）公开的线性分类层算出 **LLR（对数似然比）**：

| LLR | 判定 |
| --- | --- |
| > 0 | 判为 AI 生成（原论文规则） |
| −1.30 ~ 0 | 存疑 |
| < −1.30 | 判为实拍 |

支持 **分块检测**（2×2 / 3×3 / 4×4）：照片里只有一部分是 AI 图（比如摆在模特旁边的打印件）时用。输出带标注图片 + `鉴别结果.csv`。

![示例：基督升天（Met 公有领域藏品），2×2 分块](examples/Met_436835_Ascension_of_Christ_1513_鉴别.jpg)

## 同系列

| 仓库 | 工具 | 名字来源 |
| --- | --- | --- |
| [Sextans](https://github.com/0000000042/Sextans) | AI 视觉工作站 | 六分仪座 · MoM-z14 |
| [Fornax](https://github.com/0000000042/Fornax) | 存在必要性 | 天炉座 · JADES-GS-z14-0 |
| **UrsaMajor**（本仓库） | AI 图像鉴别器 | 大熊座 · GN-z11 |
| [Cetus](https://github.com/0000000042/Cetus) | AI 识别框工具 | 鲸鱼座 · Earendel |

## 一键部署（Windows 10 / 11，64 位）

**不需要装 Python，不需要管理员权限，不需要懂电脑。**

1. 打开 [Releases 页面](https://github.com/0000000042/UrsaMajor/releases/latest)，下载 **`Install-UrsaMajor.bat`**（或者在本仓库直接下载 `一键部署.bat`）。
2. 双击它。黑色窗口会自动下载、解压、在桌面建快捷方式，然后打开程序。模型约 1.2 GB，第一次需要一点时间。
3. 以后从桌面的快捷方式打开。

- 下载断了：再双击一次，已下载的文件会跳过，断点续传。
- 想更新/修复：同样再双击一次。
- 想卸载：删掉 `%USERPROFILE%\DFY\UrsaMajor` 文件夹和桌面快捷方式即可，没有写注册表。
- Windows 提示“已保护你的电脑”：点“更多信息”→“仍要运行”（脚本没有数字签名；内容就在本仓库，可以先打开看）。

## 用法

- 双击打开：选图片或文件夹 → 开始鉴别。结果在旁边的 `鉴别输出\`。第一次加载模型要十几秒。
- 命令行：`UrsaMajor.exe --cli <图片或文件夹> [--out DIR] [--grid 0|2|3|4] [--no-annotate]`
- 详细说明（含实测命中率）：[docs/说明.txt](docs/说明.txt)

## 实测（Synthbuster 抽样 167 张，原作者在本机复核）

- 实拍判对 93%（阈值 0）；GLIDE 100%、SD 1.3 83%、DALL·E 2/3 58%、SD 1.4/2 42%、**Midjourney v5 / Firefly / SDXL 只有 25%**。
- 只看排序能力 AUC：全部 0.904，最差 Midjourney v5 0.801。
- ONNX 模型与 PyTorch 原版逐张核对：最大差值 0.00007，判定 100% 一致。

## 从源码运行 / 自己打包

```powershell
git clone https://github.com/0000000042/UrsaMajor.git
cd UrsaMajor
python -m pip install -r requirements.txt
# 模型：从 Release 下载 clipdet.onnx 和 clipdet_weights_01~25.bin（共 26 个），放进 src\模型\
python src\clipdet_app.py
build_exe.bat          # 打包成 dist\UrsaMajor\UrsaMajor.exe，再把“模型”文件夹放到 exe 旁边
```

## 依赖

| 组件 | 版本（发布包实际使用） | 授权 |
| --- | --- | --- |
| Python | 3.11.9 | PSF |
| numpy | 2.4.6 | BSD-3-Clause |
| Pillow | 13.0.0 | MIT-CMU |
| onnxruntime | 1.32.0 | MIT |
| PyInstaller（仅打包） | 6.22.3 | GPL-2.0 + 例外 |
| 模型 clipdet.onnx + 25 个 .bin | CLIP ViT-L/14（LAION CommonPool XL s13B b90K）+ 线性层 clipdet_latent10k_plus，合并导出为 ONNX | MIT（主干）+ Apache-2.0（线性层） |

## 授权

本仓库以 **Apache-2.0** 发布（见 [LICENSE](LICENSE)，与上游 grip-unina 代码一致）。第三方声明见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

## 使用限制

**有法律约束力的：** 再分发时保留 LICENSE、NOTICE 与第三方版权声明（Apache-2.0 第 4 条）。

> 下面的“使用须知”不是在开源许可证之外附加的法律条款（AGPL/Apache 都不允许再加限制），而是作者对使用方式的明确要求和免责说明；**真正有法律约束力的限制**单独列在前面。

**使用须知：**
- **结果是参考数值，不是鉴定结论。** 不得作为新闻真伪、法律证据、学术不端、版权纠纷、比赛判罚的唯一依据。
- 对较新的生成器（Midjourney v6/v7、Flux、SDXL、Firefly 等）命中率低；翻拍、截图、重压缩、缩图都会让判断变差。
- 误判会伤害真实的人（把真实照片判成 AI，或反过来）。公开指认他人作品“是 AI 做的”之前，请找更多证据。
- 软件按“现状”提供，没有任何担保。

## 来源

- Cozzolino, Poggi, Corvi, Nießner, Verdoliva, *Raising the Bar of AI-generated Image Detection with CLIP*, CVPR Workshops 2024 — https://arxiv.org/abs/2312.00195
- 代码与权重：https://github.com/grip-unina/ClipBased-SyntheticImageDetection（Apache-2.0）
- CLIP 主干：https://huggingface.co/laion/CLIP-ViT-L-14-CommonPool.XL-s13B-b90K（MIT）
- 测试集：Synthbuster https://zenodo.org/records/10066460 ；RAISE（实拍，GRIP 提供，仅限研究用途，故本仓库不附测试图）
- 示例图：The Metropolitan Museum of Art 公有领域藏品（CC0）
