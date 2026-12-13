# インストールと連携

## T14 への導入・更新

このリポジトリで以下を実行し、再起動後に Plasma を選びます。更新する場合は先に `git pull --ff-only` を実行してください。

```sh
./install-dotfiles.sh "$HOME/develop/dotfiles"
cd "$HOME/develop/dotfiles"
sudo nixos-rebuild boot --flake "path:$PWD#t14g6"
```

ほかの環境では、Home Manager の `imports` に [default.nix](../default.nix) を追加し、設定を反映します。パネルの「ウィジェットを追加」で「AI Usage Monitor」を選びます。plasma-manager でパネルに自動追加する場合は、代わりに [panel.nix](../panel.nix) を指定します。

## Claude Code

`~/.claude/settings.json` に次の設定を追加します。すでにステータス行を設定している場合は、既存のコマンドが受け取る入力を `ai-usage claude-status` にも渡してください。

```json
{
  "statusLine": { "type": "command", "command": "ai-usage claude-status" }
}
```

## OpenCode Go と Command Code GOAT

使うサービスのコマンドを実行し、APIキーを入力します。Command Code は個人用のキーを使います。

```sh
ai-usage connect go
ai-usage connect cmd
```

キーは `~/.config/ai-usage/` の `go.key` または `cmd.key` に、本人だけが読める平文で保存します。該当ファイルを削除すると連携を解除できます。

## 表示の見方

「—」は記録なし、「上限未取得」は残量不明です。利用枠を連携していなくても、この端末に対応する履歴があればトークン数を集計します。30日間の集計は今日を含む直近30日分で、契約の請求期間とは異なる場合があります。

「今すぐ更新」を押すと、Codex と Claude Code は最新の記録を読み直し、ほかの連携済みサービスには残量を問い合わせます。
