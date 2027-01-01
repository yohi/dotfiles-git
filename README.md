# dotfiles-git

Git のグローバル設定および LazyGit 関連の設定（AI 搭載コミットメッセージ生成機能を含む）を管理するコンポーネントです。

## 管理と共存関係

> [!IMPORTANT]
> 本リポジトリは [dotfiles-core](https://github.com/yohi/dotfiles-core) によって管理されるコンポーネントの一つです。

> [!WARNING]
> **使用時の注意点**
> 本リポジトリは `dotfiles-core` の共通 Makefile ルール（`common-mk`）に依存しており、実行時には `common-mk` へのシンボリックリンクが必要です。そのため、**本リポジトリ単体での使用（クローンしての利用）はサポートされていません。**
>
> 推奨される使用方法は、`dotfiles-core` リポジトリから `make setup` を実行し、適切なディレクトリ構造とシンボリックリンクが構成された状態で利用することです。

## 主要機能

- **Git グローバル設定**: エイリアス、フック、グローバルな `.gitignore` の自動管理。
- **LazyGit 統合**: 直感的な TUI による Git 操作と高度なカスタム設定。
- **AI 搭載コミット生成**: `lg-gemini-commit` による Conventional Commits 準拠のコミットメッセージ生成。
- **PR 説明文の生成**: `lg-gemini-pr` によるプルリクエスト説明文の自動生成。

## ディレクトリ構成

```text
.
├── Makefile
├── README.md
├── AGENTS.md
├── _mk/                    # Makefile sub-targets
├── _docs/                  # Detailed documentation
├── lazygit/                # [Link Target] Lazygit configuration → ~/.config/lazygit
│   ├── config.yml          # Main configuration file
│   ├── _bin/               # Public commands for lazygit
│   ├── _scripts/           # Internal helpers
│   ├── _tests/             # Test scripts
│   └── examples/           # Configuration examples
│       └── lazygit-config-snippet.yml
└── DOTFILES_COMMON_RULES.md # Shared rules link
```

## 導入方法

このコンポーネントは [dotfiles-core](https://github.com/yohi/dotfiles-core) によって管理されています。

### 1. セットアップ

コンポーネントのディレクトリから以下のコマンドを実行します。これにより、必要なシンボリックリンクと初期設定が自動的に行われます：

```bash
make setup
```

> **Note**: `make setup` ターゲットは内部で `make setup-git` を実行します。これにより、必要なシンボリックリンク（`~/.config/lazygit/config.yml`）の作成と初期設定が自動的に行われます。

#### 既存の設定を保持したい場合
すでに `~/.config/lazygit/config.yml` をカスタマイズしている場合は、`make setup` を実行する代わりに、`lazygit/examples/lazygit-config-snippet.yml` の内容を既存の設定ファイルに追記してください。この例には、新規 Worktree の配置候補を `.worktrees` にする `worktree.defaultPath` の設定も含まれています。

### 2. スクリプトの PATH 設定

`lazygit/_bin/` のスクリプト（`lg-gemini-commit` 等）は、`dotfiles-zsh` コンポーネントを併用している場合、自動的に `$PATH` に追加されます。

## Git Worktreeの利用

### 配置候補

Worktreeの新規作成時は、`worktree.defaultPath` で次の配置候補を指定します。Lazygit v0.65.1の公式ソースで設定型と候補計算を確認していますが、最初に対応したバージョンは未確認です。v0.65.1より前のバージョンでの対応状況も未確認のため、利用時はバージョンと設定読み込みを確認してください。セットアップ時の自動更新は行いません。

- 通常の開発Worktree: リポジトリルートの `.worktrees/<branch-name>/`
- OpenCode Native Worktree: リポジトリルートの `.native-worktrees/<task-name>/`

`worktree.defaultPath` は候補であり、配置を強制しません。既存Linked Worktreeがあれば、その親ディレクトリが先に候補として表示されます。新規作成時は正規リポジトリルート直下の `.worktrees/` を選んでください。`feature/foo` のようなスラッシュを含むブランチでは、候補の親をよく確認し、`.worktrees/feature/foo/feature/foo/` のような二重ネストを避けてください。

既存の規則外Worktreeは移動・削除しません。通常Worktreeの削除は利用者が行い、OpenCode Native管理のWorktree削除は管理状態を考慮して原則OpenCodeに委譲してください。

### 終了後にShellのCWDを切り替える

LazygitのWorktree切り替え先を起動元Shellにも反映するには、関数をShellプロファイルでsourceします。

```bash
source "$HOME/dotfiles/components/dotfiles-git/lazygit/_shell/lazygit-worktree.zsh"
```

読み込み後は通常どおり `lg` を実行します。関数の読み込み時に既存の `lg` alias を解除します。Lazygitが正常終了し、有効な移動先が出力されている場合だけCWDを切り替えます。非0終了、移動先がない場合、移動先が無効な場合は元のCWDを維持し、Lazygitの終了ステータスを返します。関数は起動ごとに専用の一時ファイルを使うため、並行起動でも出力先が混ざりません。

### Git ignore

`make setup-git` は既存の `~/.config/git/ignore` symlinkと `core.excludesfile` 設定を使い、`.worktrees/` と `.native-worktrees/` をglobal ignoreします。

## 詳細: AI 搭載ツール

Gemini AI を活用した強力な開発補助ツールを提供し、日々の Git 操作を効率化します。

### 1. LazyGit & Gemini AI コマンド (Ctrl+a)

LazyGit の `Files` コンテキストで `Ctrl+a` を押すことで、`lg-gemini-commit` が `staged diff` を解析し、最適なコミットメッセージを生成します。

- **Conventional Commits v1.0.0 準拠**: `feat`, `fix`, `docs`, `refactor` などを適切に付与します。
- **破壊的変更の検知**: 重大な変更が含まれる場合、`!` や `BREAKING CHANGE:` を自動付与します。
- **バリデーション機能**: 生成文が規約に違反している場合はコミットを実行せず、エラーを返します。

### 2. PR 説明文の生成 (`lg-gemini-pr`)

ブランチ間の差分を元に、GitHub/GitLab 等のプルリクエスト作成時に使える説明文の草案を生成します。

### 手動実行での確認

LazyGit を介さず、コマンドラインからも直接実行して動作を確認できます：

```bash
# 変更をステージングした後
lg-gemini-commit
```

## 環境設定

以下の環境変数を使用して、AI ツールの動作を詳細にカスタマイズできます：

| 変数名 | 既定値 | 内容 |
| --- | --- | --- |
| `MAX_DIFF_LINES` | `800` | Gemini に渡す staged diff の最大行数 |
| `GEMINI_MODEL` | `gemini-2.0-flash-exp` | 使用する Gemini モデル |
| `SMALL_DIFF_MODEL` | `gemini-2.0-flash-lite-preview` | 小規模な diff 用の高速モデル |
| `MODEL_SWITCH_LINES` | `200` | 小規模モデルに切り替える行数しきい値 |
| `TIMEOUT_SECONDS` | `30` | Gemini CLI のタイムアウト秒数 |

## 開発・テスト

提供されているスクリプトの多くは、`lazygit/_tests/` 配下のシェルスクリプトでテスト可能です：

```bash
bash lazygit/_tests/lazygit-ai-commit/test-message-generation.sh
```

## ライセンス

MIT
