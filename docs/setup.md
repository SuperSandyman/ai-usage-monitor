# インストールと連携

## Nix / Home Manager

Home Manager の `imports` に [default.nix](../default.nix) を追加し、設定を反映します。パネルに自動追加したい場合は、代わりに [panel.nix](../panel.nix) を指定してください。

反映後、パネルの「ウィジェットを追加」で「AI Usage Monitor」を選びます。plasma-manager を使わない場合も、パネルの編集モードから同じように追加できます。

## 手動インストール

このリポジトリで次を実行します。

```sh
./install.sh
```

`~/.local/share/ai-usage/usage.py`、`~/.local/bin/ai-usage`、`~/.local/share/plasma/plasmoids/dev.sandyman.aiusage` を作成します。`~/.local/bin` が `PATH` に含まれていることを確認し、Plasma を再起動するかログインし直してから、パネルにウィジェットを追加してください。

更新する場合は、リポジトリで `git pull --ff-only` を実行してから `./install.sh` をもう一度実行します。

## 各サービスの連携

### Codex

設定は不要です。`~/.codex/` 以下の利用記録を読み取ります。`CODEX_HOME` を設定している場合はそちらを使います。

### Claude Code

`~/.claude/settings.json` に次の設定を追加します。すでにステータス行を設定している場合は、既存のコマンドが受け取る入力を `ai-usage claude-status` にも渡してください。

```json
{
  "statusLine": { "type": "command", "command": "ai-usage claude-status" }
}
```

`CLAUDE_CONFIG_DIR` を設定している場合は、そのディレクトリの `projects` 以下を読み取ります。

### Antigravity

`agy` にログインし、`agy` コマンドに `PATH` が通っている状態にします。`~/.gemini/antigravity-cli/brain/` と `~/.gemini/antigravity/brain/` の記録を使います。

### OpenCode Go と Command Code GOAT

使うサービスのコマンドを実行し、API キーを入力します。Command Code は個人用のキーを使います。

```sh
ai-usage connect go
ai-usage connect cmd
```

キーは `~/.config/ai-usage/` の `go.key` または `cmd.key` に、本人だけが読める平文で保存します。該当ファイルを削除すると連携を解除できます。

## 表示の見方

「—」は記録なし、「上限未取得」は残量不明です。利用枠を連携していなくても、この端末に対応する履歴があればトークン数を集計します。30 日間の集計は今日を含む直近 30 日分で、契約の請求期間とは異なる場合があります。

「今すぐ更新」を押すと、Codex と Claude Code は最新の記録を読み直し、ほかの連携済みサービスには残量を問い合わせます。

## データの保存先

- キャッシュと集計結果: `~/.cache/ai-usage/`
- API キー: `~/.config/ai-usage/*.key`
- OpenCode の履歴: `~/.local/share/opencode/opencode.db`（読み取り専用）
