# 腾讯云混元 ASR 3.0（云端）

用户在 Skill 开头选择腾讯云作为识别引擎时执行。若用户选择 Qwen3，读取 [本地路由](local-router.md)。目标：Speechless 通过内置 `TencentASRPlugin` 接入腾讯云实时识别，界面显示「腾讯云混元 ASR 3.0（正式版）」，引擎标识 `tencent-cloud-asr`，模型 `Hy-ASR`，语言 `auto`。

## 1. 腾讯云控制台准备（使用者操作）

1. 打开腾讯云控制台，开通「语音识别」服务；实时语音识别按量计费，提醒使用者核对账户状态。
2. 在语音识别控制台获取 AppID，在「访问管理 → API 密钥管理」准备同一账号有语音识别权限的 SecretID、SecretKey。实时 WebSocket 使用签名鉴权，TokenHub 的 Bearer API Key 适用于另一接口。[腾讯云实时识别文档](https://cloud.tencent.com/document/product/1093/135476)
3. 凭据红线：AppID、SecretID、SecretKey 只能由使用者在本机安全字段中输入，不得写入聊天、命令、日志、截图或 Skill 文件。

## 2. Speechless App 原生路径

首次打开 Speechless 时，引导页选择「腾讯云混元 ASR 3.0（云端）」：

1. 确认页面说明音频会发送到腾讯云，密钥只保存到本机 Keychain。
2. 使用者在三个 SecureField 中亲自填入 AppID（纯数字）、SecretID（字母数字）、SecretKey（ASCII），可选填写混元热词表 ID（字母、数字、`-`、`_`）。
3. 点击保存并设为默认引擎。引导会自动启用 `TencentASRPlugin` 并切换到 `tencent-cloud-asr` / `Hy-ASR` / `auto`。若不联网或插件尚未加载，页面会提示重新打开或到设置页确认。
4. 核对 Keychain 服务名（只核对名称，不读取明文）：Debug 为 `com.typewhisper.mac.dev.apikey.local.tencentcloud.asr.account-v1`；Release 为 `com.typewhisper.mac.apikey.local.tencentcloud.asr.account-v1`。热词 ID 存 UserDefaults，不是密钥。

`TencentASRPlugin.bundle` 已内置于 `Speechless.app/Contents/PlugIns/`，版本 1.1.0。不要在 Speechless 中再安装旧产物或第二个同标识 bundle。

## 3. 可选热词与设置页

项目名、产品名被听成同音词时，由使用者在腾讯云控制台创建热词表，再把热词表 ID 填入 Speechless 引导或插件设置。修改后用同一句演示句复录，核对原始转写变化。热词表 ID 属于账户信息，截图或文档中遮挡。

在设置页可核对：听写引擎为腾讯云混元正式版、语言自动、麦克风权限与输入电平正常。若用户选择个人自学习或实验性 5 倍速上传，先说明其仍属可选且需实测，不默认开启，也不自动上传历史语料。

## 4. 验收

1. 用使用者自己的腾讯云账号，按下听写快捷键（作者常用 Fn + 左 Control + 左 Option）说「把 JSON 转成 CSV，字段名保留英文，空值留空」，再按一次结束。
2. 在历史记录核对本次 `engine=tencent-cloud-asr`、`model=Hy-ASR`（或界面混元正式版）且原始转写正确。
3. 连续测三条不同长度的话，确认延迟、稳定性和费用状态可接受。
4. 用公开合成音频做文件级演示只能证明该路径，不代表真实麦克风或热词通过。

## 5. 边界与故障排查

| 现象 | 排查顺序 |
| --- | --- |
| 录音状态起不来 | 麦克风权限 → 输入设备电平 → 快捷键冲突 |
| 录到了但报错/无结果 | 腾讯云语音识别是否开通 → AppID/SecretID/SecretKey 是否正确 → 是否选混元正式版 → 网络能否访问腾讯云 |
| 超过 5 分钟 | 混元单次实时 300 秒上限；长会议或超长录音用本机 Qwen3。不要依赖旧版云端自动重识别流程 |
| 术语总被听错 | 云端热词表是否已建并填入 ID → 本机词典纠错兜底 |
| 中英混说漏英文词 | 先看原始转写再对照最终文字，区分识别问题与后处理问题 |

`Hy-ASR` 支持普通话、英语与粤语/多方言（含潮汕话等）自动检测的预期；真实方言准确率、个人热词与付费额度须按目标账号现场验收。

## 6. 回退与清理

听写引擎切回 Qwen3 或其他可用引擎；在插件页停用腾讯云插件；若要清除密钥，只由使用者在本机 Keychain 和管理控制台处理。不要经命令行读取或打印密钥明文。

## 给 AI 执行者的检查清单

- [ ] 已确认使用者选择云端，并告知音频会发往腾讯云
- [ ] 三项凭据由使用者本人输入，全程未记录明文
- [ ] 内置插件无需重复安装，模型为混元正式版且语言为自动
- [ ] 已用真实演示句核对历史标识，且 300 秒边界已告知
- [ ] 已说明热词、方言识别和云端额度需目标账号确认
