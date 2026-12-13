# AI Usage Monitor

KDE Plasma 6 のパネルから、AI サブスクリプションの残量とローカルのトークン使用量を確認するウィジェットです。

Plasma の配色、フォント、ボタンと残量バーを使用します。以下はサンプルデータでの表示です。

| Breeze Dark | Breeze Light |
| --- | --- |
| ![Breeze Dark の7日間表示](docs/preview.png) | ![Breeze Light の7日間表示](docs/preview-light.png) |

パネルには取得できた枠のうち、残りの割合が最も少ないものを表示します。ポインターを重ねるとサービス名と対象の枠が分かります。

- クリックで直近7日間または30日間を表示。今日を含む端末の現地日付で区切ります。
- 棒グラフにポインターを合わせるとその日の正確な集計値を表示します。
- サービス行を選ぶとグラフを絞り込み、各枠の残量とリセット日時を表示します。同じ行をもう一度押すと全体に戻ります。
- 「—」は記録なし、上限未取得は残量不明です。残量とトークン数は別々に集計します。

## データと連携

| サービス | この端末のトークン記録 | 公式の使用枠を読み取る方法 |
| --- | --- | --- |
| Codex | `$CODEX_HOME/{sessions,archived_sessions}` の累積値の差分 | 同じログ内で最後に報告されたCodexの枠。CLI使用後に更新 |
| Claude Code | `$CLAUDE_CONFIG_DIR/projects` の応答。重複IDを除外 | [statusLine](https://code.claude.com/docs/en/statusline) 経由で5時間・7日間 |
| Antigravity | `~/.gemini/{antigravity-cli,antigravity}/brain` 内の transcript.jsonl にある PLANNER_RESPONSE の明示的なカウンター | [agy usage --json](https://antigravity.google/docs/cli/commands/usage/) が使えるログイン済みCLI。割合を返すモデルグループ別の枠 |
| OpenCode Go | `$XDG_DATA_HOME/opencode/opencode.db` 内の providerID が opencode-go の応答 | [Go usage API](https://opencode.ai/docs/console/go/) から5時間・週・月 |
| Command Code GOAT | `~/.commandcode/projects` のアシスタント応答 | CLI 1.96.1 と同じ billing/credits の windowLimits から5時間・週。[公式の利用状況](https://commandcode.ai/usage) |

接続していないサービスも、対応する履歴があればトークンを集計します。Codex と Claude Code の既定ディレクトリはそれぞれ ~/.codex と ~/.claude です。集計値には報告されたキャッシュ読み書きを含みます。ローカル履歴には他のプランやAPI利用が混在する場合があり、他の端末、削除されたログ、対応していない形式の記録は含まれません。30日グラフは契約の請求期間とは独立しています。

### API キーを使う連携

必要なものだけ実行してください。Go は Go のキー、Command Code は個人アカウントの API キーを入力します。入力は画面に表示されません。

```sh
ai-usage connect go
ai-usage connect cmd
```

各キーは `~/.config/ai-usage/{go,cmd}.key` に所有者だけが読める平文ファイルとして保存します。削除するとその連携を停止します。Git や Nix 式にキーを含めないでください。外部リクエストは各サービスの固定 HTTPS 宛先にのみ送ります。Antigravity は PATH に agy があれば同 CLI から照会します。Command Code の応答形式は CLI の変更に伴い変わる可能性があります。組織別の枠には対応していません。

### Claude Code

既存の statusLine がない場合は ~/.claude/settings.json に次の項目を追加します。既存の設定があればそのコマンドで標準入力の JSON を `ai-usage claude-status` にも渡せます。使用枠が含まれていない場合、推測値は作りません。

```json
{
  "statusLine": { "type": "command", "command": "ai-usage claude-status" }
}
```

## インストール

NixOS、Home Manager、KDE Plasma 6 と Plasma5Support の executable データエンジンを使用します。Home Manager の imports にこのディレクトリの default.nix を追加してください。plasma-manager を使う場合は panel.nix を代わりに指定すると、次のPlasmaログイン時にタスクマネージャーがある各パネルに一度だけ追加します。手動での追加は「ウィジェットを追加」から AI Usage Monitor を選びます。

T14 の dotfiles には local/ai-usage-monitor/panel.nix を条件付きで読み込む設定があります。以下はその構成用のインストールと更新手順です。

```sh
./install-dotfiles.sh "$HOME/develop/dotfiles"
cd "$HOME/develop/dotfiles"
sudo nixos-rebuild boot --flake "path:$PWD#t14g6"
```

再起動後に Plasma を選択します。インストーラーはローカルの非公開リポジトリから実行に必要なファイルだけをコピーします。更新時はこのリポジトリで git pull --ff-only を実行してから同じ手順を繰り返します。

## 動作確認

```sh
python3 -m unittest -v
ai-usage --refresh
plasmawindowed dev.sandyman.aiusage
```

自動更新は現地時刻の **0時・6時・12時・18時** が目安です。初回起動時やスリープ復帰後は当該時間帯の集計結果がなければ更新します。パネルを開くたびに同じ時間帯の結果を再利用します。

右下の **今すぐ更新** または `ai-usage --refresh` で、手動でローカルの記録を再集計し、連携済みのオンライン使用枠も再照会します。Codex と Claude Code は最後に記録された使用枠を読み直します。別画面での手動更新はパネルを開き直すと反映されます。

集計キャッシュは ~/.cache/ai-usage に保存し、プロンプトや応答本文、API キーは記録しません。リセット時刻を過ぎた枠は次の取得まで非表示です。時刻のない枠は15分で失効します。
