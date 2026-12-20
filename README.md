# 轻账 · QingZhang

**本软件由 AI（OpenAI Codex）根据用户需求编写。** 项目尚处于试用阶段，使用前请保留原始账本，核对导入结果并定期备份。

轻账是一款离线 Android 借出账本。按人记录每次借出、垫付和还款，随时查看还有多少钱没收回。支持同一个人多次借钱、分次偿还。

[下载 v1.1.0 试用版](https://github.com/LTDJ114514/QingZhang/releases/tag/v1.1.0)　·　[使用说明](docs/guide.md)　·　[MIT 许可](LICENSE)

<p>
  <img src="docs/pref390-monet.png" width="31%" alt="跟随系统配色的外观设置">
  <img src="docs/pref390-dark.png" width="31%" alt="深色模式与快捷金额">
  <img src="docs/note390-1.png" width="31%" alt="旧账识别和核对">
</p>

界面预览由 Flutter 测试引擎生成，使用模拟色板与虚构数据。

## 从第一笔开始

1. 添加借款人，点姓名旁的加号，选择金额并确认借出。
2. 收到还款时选择「还款」。默认先抵扣最早的未清借款，也可以指定一笔或全部结清。
3. 在个人页查看每次往来后的余额，或生成对账单图片。减免和坏账单独记录，不计入实收。

| 功能 | 用法 |
| --- | --- |
| 旧账迁移 | 选择中文截图、TXT 或粘贴笔记。核对同名人员、重复流水和余额后整批导入 |
| 到期提醒 | 设置还款期限、长期未还天数和每日检查时间 |
| 记账习惯 | 自定义快捷金额、列表密度、排序和默认记账类型 |
| 个性化 | Android 12 起支持莫奈取色，另有五套配色和深浅模式 |
| 隐私 | 系统生物识别或锁屏凭据、桌面金额隐藏、加密备份 |
| 导出 | Excel 流水、对账图片和可恢复的加密备份 |

## 安装和数据安全

试用包适用于 Android 11 及以上 ARM64 手机，使用调试证书签名。升级前请先在「设置 → 备份账本」导出并保存密码。卸载会清除本机私有账本和密钥。CI 构建的 APK 签名可能不同，无法保证覆盖安装。

应用没有联网权限。截图使用内置中文识别模型在设备上处理。请逐笔核对识别结果，特别是同日多笔、姓名、日期和小数点。Excel、图片和 OCR 草稿均为明文。请勿在公开的 Issue 中上传真实账本或凭证。

## 构建

开发环境采用 Flutter 3.50.3、Dart 3.14.3、JDK 17、Android SDK 36。

```sh
flutter pub get
dart test/check.dart
dart test/legacy_check.dart
flutter build apk --release --target-platform android-arm64
```

可选的 Windows 截图识别工具源文件位于 [tool](tool)。在装有简体中文 OCR 和 Dart SDK 的 Windows x64 设备上运行 `tool/build.ps1` 生成工具。Android 端可独立导入旧账。

## 已知限制

- 单个附件最多 4 MiB，整个账本加密前的 JSON 最多 24 MB。
- 提醒可能受系统省电策略影响。尚未完成不同品牌真机上的 OCR、指纹、小组件和通知验证。
- 当前版本可撤销最近一次保存。关掉应用或继续保存后，需通过备份恢复。

项目自有代码采用 MIT 许可。第三方依赖和 Gradle Wrapper 保留各自许可，配色算法许可见 [Material Color Utilities](Material-Color-Utilities-LICENSE)。
