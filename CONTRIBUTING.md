# 参与 Lost

- **创作战役**　从[战役工坊](docs/content/creator.md)新建独立目录，只编辑该战役的源文件。优先用最小原创示例复现问题，保留原作关卡和存档。
- **修改工具**　Python 3.11+，在仓库根目录执行以下命令。引擎改动另按[测试说明](tests/README.md)运行对应 Godot 4.8 用例，界面改动附实际操作结果。
- **提交素材**　先核对[授权范围](LICENSING.md)。记录相对路径、作者、来源、具体许可版本、改动、署名方式、修改及商用权限与证明。素材随战役交换时填写[资源包](docs/content/media.md)署名。不要上传 ROM、提取物、授权不明的内容、密钥或私人存档。
- **提交修改**　在 PR 说明目标、受影响的目录、复现步骤、已运行和跳过的测试，以及新增代码和依赖的来源。请确认你有权按拟定的 MIT 许可贡献相关代码。非代码内容单独说明。权属争议先提供文件路径与来源，不要在公开讨论中附上敏感材料。

```sh
python -m pip install -r tools/content/requirements.txt
python -m unittest discover -s tests/content -v
python tools/release/kit.py --check
```

请检查待提交文件，排除本地生成的 content_runtime、.godot、tests/.runtime_saves、导出程序和核查台账。打包前阅读[发行流程](docs/release/README.md)。
