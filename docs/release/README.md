# P11 开源发行准备

**当前仅供本地审阅。** 已选择 MIT，代码署名、非代码材料的授权说明和最终内容复核待完成。见[许可范围](../../LICENSING.md)与[素材核查](assets.md)。

| 交付对象 | 可验证的内容 | 当前限制 |
| --- | --- | --- |
| 独立工坊源码 ZIP | 新建战役、地图与部署编辑、回合预览、自有媒体管理、复制 AI 指令、JSON 校验 | 仅含源码、格式、示例、界面和精简文本目录。没有游戏运行时或试玩。 |
| 完整工程、Git 源码快照、游戏导出及本地工坊 EXE | 本地开发和兼容性测试 | 含待核素材或依赖，禁止作为本次公开候选包。 |

发行前先确认托管范围。P11 核查时 GitHub 主仓库已公开，基线 `6acee448` 已跟踪原版图标、音频和 tools/raw_assets。优先由仓库所有者评估限制访问及对协作者的影响，另行处理历史提交、分支、标签、附件与已存在的副本。建议独立工坊以审定后的文件创建独立仓库，避免携带原工程历史。不要在混合仓库打公开发行标签或把平台自动生成的源码归档当作工坊 ZIP。

## 1. 本地准备与验证

使用包含 P7 到 P11 文件的同一工作树。在根目录运行，需 Git、Python 3.11+。选择仓库外的空目录，所有输出均使用新文件名。台账可能包含未公开的文件名，请留在本地。

```sh
python -m pip install -r tools/content/requirements.txt
python tools/release/audit.py --out ../inventory.json --ledger ../rights.csv
python -m unittest discover -s tests/content -v
python tools/release/kit.py --check
python tools/release/kit.py --out ../LostCreator-review.zip
python tools/release/kit.py --verify ../LostCreator-review.zip
```

- 盘点覆盖 Git 已跟踪和未被忽略的未跟踪文件，读取工作树当前字节。遇到敏感扩展名、受限生成目录、无法读取的文件或链接时返回 2。不会扫描 Git 历史、归档内部、被忽略的未跟踪文件或文本中的凭据。成功状态仍是 REVIEW_REQUIRED。
- [打包器](../../tools/release/kit.py)按路径白名单读入 UTF-8 文本，固定顺序和时间戳，生成 SHA256SUMS。把源码、模板、样例或插图改动后需重新核对。验证会先与当前源码重建的 ZIP 逐字节比较，再在临时目录解压，校验示例、新建战役并检查地图和媒体接口。
- 手动按[包内指南](../../tools/release/kit/README.md)在全新目录启动，确认隐藏引擎和试玩入口，建图、修改部署、保存、校验和复制 AI 指令。只将新战役目录带回完整工程验证，勿覆盖完整工程的 data。
- [持续集成](../../.github/workflows/creator-checks.yml)在 PR、main 推送或手动触发时运行 Ubuntu 测试、盘点、工坊自检、两部示例战役编译检查和 JS 语法检查。权限只读，无上传和发布步骤。完整游戏与桌面导出仍需另按[项目测试说明](../../tests/README.md)验收。

## 2. 审批记录与正式构建

核对每个候选文件、代码贡献者、依赖和署名证据，保存审阅记录。仅在权利人确认后，由维护者填写 [approval.json](../../tools/release/approval.json)。

| 字段 | 要求 |
| --- | --- |
| code_license、year、copyright_holder | MIT、实际版权年份和经确认的署名。不要猜测账号名或填写占位符。 |
| noncode_notice | 逐项写明示例、文档、精简目录和插图的授权、署名与限制。需附独立许可文件时先补充白名单并重新审阅。 |
| reviewed_payload_sha256 | 已审阅的同一版本 `kit.py --check` 输出的载荷指纹。与最终 ZIP 的 SHA256 不同。 |
| reviewed_final_sha256 | 录入前述字段后运行 `python tools/release/kit.py --review-notices`。此命令只显示最终声明和指纹。审阅无误后登记指纹，它覆盖最终文件清单，含替换后的 LICENSE 和 NOTICE。改署名、年份或声明均需重审。 |

```sh
python tools/release/kit.py --public --check
python tools/release/kit.py --public --out ../LostCreator-source.zip
python tools/release/kit.py --public --verify ../LostCreator-source.zip
```

正式模式生成 LICENSE 和 NOTICE。它只在本地检查字段及载荷一致性，无法证明填报人身份或授权真实性。复核批准文件、构建脚本和最终 ZIP 中的声明，记录源码版本、构建环境、清单和最终 ZIP SHA256。发布前在干净目录重复上节操作。若上游授权或文件有变化，撤回批准、重新盘点并生成新版本。

## 3. 发布和撤回

得到独立发布授权后，在审定的目标仓库发布经复核的版本和校验值。发行说明列出依赖、创作范围、升级方式和已知限制。发现权属或打包问题时停止分发、标明受影响版本和哈希、联系维护者核实，换版本重新验证。完整游戏另走授权、引擎导出、存档兼容和真机测试流程。
