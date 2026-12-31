# AI Usage Monitor

KDE Plasma 6 のパネルに、AI サービスの利用枠の残り具合と、この端末で使ったトークン数を表示するウィジェットです。

| ダーク | ライト |
| --- | --- |
| ![ダーク配色の表示例](docs/preview.png) | ![ライト配色の表示例](docs/preview-light.png) |

## 特徴

- 取得できた利用枠のうち、残りの割合が最も少ないものをパネルに表示します。
- クリックすると、この端末で使ったトークン数を過去 7 日・30 日で確認できます。
- サービス名を押すと、利用枠ごとの残量とリセット日時が分かります。
- 1 日 4 回（0 時・6 時・12 時・18 時ごろ）自動更新します。手動でも「今すぐ更新」を押せます。
- 履歴の集計は端末内で完結します。

## 対応サービス

| サービス | 利用枠の取得方法 |
| --- | --- |
| Codex | 設定不要。直近の利用記録から取得 |
| Claude Code | [ステータス行を設定](docs/setup.md#claude-code) |
| Antigravity | `agy` にログイン |
| OpenCode Go | `ai-usage connect go` |
| Command Code GOAT | `ai-usage connect cmd` |

## インストール

KDE Plasma 6、Python 3、`kpackagetool6` を含む Plasma の標準環境が必要です。追加の Python パッケージは不要です。

### Nix / Home Manager

Home Manager の `imports` に `default.nix` を追加します。

```nix
home-manager.users.yourname = {
  imports = [ /path/to/ai-usage-monitor/default.nix ];
};
```

パネルへの自動追加を使う場合は、代わりに `panel.nix` を指定します。設定を反映したあと、パネルの「ウィジェットを追加」で「AI Usage Monitor」を選びます。

### 手動インストール

リポジトリを取得して、次のコマンドを実行します。

```sh
git clone https://github.com/SuperSandyman/ai-usage-monitor.git
cd ai-usage-monitor
./install.sh
```

`~/.local/bin/ai-usage` と Plasma ウィジェットを `~/.local/share/plasma/plasmoids/` に配置します。`~/.local/bin` が `PATH` に含まれていることを確認し、Plasma を再起動するかログインし直してから、パネルに「AI Usage Monitor」を追加してください。

詳しい連携手順は [docs/setup.md](docs/setup.md) を参照してください。

## 使い方

「—」は記録なし、「上限未取得」は残量不明を表します。利用枠を連携していなくても、この端末に対応する履歴があればトークン数を集計します。30 日間の集計は今日を含む直近 30 日分で、契約の請求期間とは異なる場合があります。

## データとプライバシー

- 集計結果とキャッシュは `~/.cache/ai-usage/` に保存します。
- API キーは `~/.config/ai-usage/` に本人だけが読める権限で保存します。
- 端末内の履歴やトークン数を外部へ送信することはありません。利用枠の問い合わせは、連携した各サービスの API に対してのみ行います。

## 開発

```sh
python3 -m unittest -v test_usage.py
```

`usage.py` が履歴の集計と利用枠の取得を行う CLI、`plasmoid/` が Plasma 6 用の QML ウィジェットです。

## ライセンス

[MIT License](LICENSE)
