# AI Usage Monitor

KDE Plasma 6 のタスクバーで、AIの利用枠があとどれくらい残っているか確認できます。

| ダーク | ライト |
| --- | --- |
| ![ダーク配色の表示例](docs/preview.png) | ![ライト配色の表示例](docs/preview-light.png) |

## 使い方

タスクバーの数字は、取得できた利用枠のうち**残りの割合が最も少ないもの**です。

- クリックすると、この端末で使ったトークン数を過去7日・30日で確認できます。
- サービス名を押すと、利用枠ごとの残量とリセット日時が分かります。
- 1日4回（0時・6時・12時・18時ごろ）自動更新します。手動でも「今すぐ更新」を押せます。

## 利用枠の連携

| サービス | 設定 |
| --- | --- |
| Codex | 設定不要。直近の利用記録から取得 |
| Claude Code | [ステータス行を設定](docs/setup.md#claude-code) |
| Antigravity | `agy` にログイン |
| OpenCode Go | `ai-usage connect go` |
| Command Code GOAT | `ai-usage connect cmd` |

[インストールと連携の手順](docs/setup.md)
