# Speechless Release Checklist

每次发布新版本前必须逐项确认：

- [ ] 从当前源码完整编译并通过 `xcodebuild build`。
- [ ] 用 `scripts/release-dmg.sh <version> <path-to-built-Speechless.app>` 打包 `Speechless-v<version>.dmg`（至少包含 ad-hoc 签名的 `Speechless.app`）并生成 `SHA256SUMS.txt`。
- [ ] 上传 `Speechless-v<version>.dmg` 与 `SHA256SUMS.txt` 到 GitHub Release。
- [ ] 同时上传对应的完整 GPLv3 源码压缩包（如 `Speechless-v<version>-source.zip`）。
- [ ] 确认 Release 附件同时包含 DMG、`SHA256SUMS.txt` 与源码归档，更新说明写明版本、变更与验证边界。
