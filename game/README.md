# 居酒屋ほろよい堂 Phase 2

Godot 4.7.2 で、17:00 から 24:00 までの営業を1日分シミュレートします。客と店員は自動で動きます。

## GUI 起動

Godot のプロジェクトマネージャーで `game/project.godot` をインポートし、F5 で実行します。Linux の端末から起動する場合は、リポジトリのルートで次を実行します。

```bash
GODOT_BIN="$HOME/.local/opt/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64"
"$GODOT_BIN" --path game
```

「ポーズ」ボタンまたは Space キーで一時停止・再開できます。「×1」「×4」「×16」で営業速度を切り替えます。閉店時に売上、来店数、会計人数、平均満足度、食材原価が表示されます。

## ヘッドレステスト

上と同じ端末で次を実行します。混雑ケースと8シードの営業を検証し、全件合格すると `Phase 2: PASS` を出力して終了コード 0 を返します。

```bash
"$GODOT_BIN" --headless --path game --script res://tests/run_day.gd
```

## Linux でユーザーデータの作成に失敗する場合

`app_userdata` や `user://logs` の作成エラーが出る環境では、書き込み可能な絶対パスを `XDG_DATA_HOME` に指定してから起動してください。テスト結果の採取では一時ディレクトリを使いました。永続データを保存する運用では、起動ごとに同じ永続ディレクトリを指定してください。

```bash
export XDG_DATA_HOME="$(mktemp -d /tmp/izakaya-phase2.XXXXXX)"
"$GODOT_BIN" --headless --path game --script res://tests/run_day.gd
```
