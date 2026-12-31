# Lost 授权范围

维护者已选择 **MIT** 作为可授权自有代码的发行许可。版权署名待确认，尚未签发正式许可。仓库没有统一授权全部内容的根 LICENSE。当前请勿把仓库、源码快照、游戏导出包或内部审阅 ZIP 作为已获许可的发行版转发。

| 对象 | 当前处理 |
| --- | --- |
| 独立工坊代码与格式规范 | 按 [NOTICE](tools/release/kit/NOTICE.txt) 界定范围。核对贡献者、年份和权利人后，用 [MIT 模板](tools/release/kit/LICENSE-MIT.template) 生成发行包内的 LICENSE。 |
| 其他引擎代码、脚本、第三方代码 | 按文件核对作者、上游许可和贡献记录。工坊发行许可不会自动覆盖它们。 |
| 文档、示例、地形目录、界面插图 | 单独确认修改、分发、商用与署名方式，记录在发行包 NOTICE 中。 |
| 原作剧情、角色、美术、声音、字体和原始材料 | 排除在工坊代码许可之外。保留各自来源和许可，见[素材核查表](docs/release/assets.md)。 |
| 使用者自己的战役和导入素材 | 使用者自行管理权利与署名。工具不会替素材作者授予使用权。 |

正式 MIT 文本允许商业使用和闭源修改，分发副本或实质部分时需保留规定的版权及许可声明。详见 [MIT 条款](https://choosealicense.com/licenses/mit/)。[GitHub 的许可说明](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/licensing-a-repository)解释了公开可见与再分发授权的区别。

独立创作版从本机使用 Python 及 jsonschema。若另行打包 Python、Godot、插件、字体或第三方库，按实际随包组件收集版本、许可与通知，核对 [Godot 许可说明](https://godotengine.org/license/)。正式发行前按[发行流程](docs/release/README.md)逐项复核。
