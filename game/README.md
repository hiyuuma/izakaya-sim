# 居酒屋ほろよい堂

Godot 4.7.2 の7営業日スライスです。タイトルから「新しく始める」を選び、初日の開店準備に進みます。

```bash
godot --path game
```

エディターから起動する場合は `game/project.godot` を開いて F5 を押します。

- 開店準備で価格を変更し、条件を満たしたメニューを購入できます。「配置」では家具を選び、緑のマスをクリックします。評判が星2に達すると座敷席を置けます。
- 営業中は ×1／×2／×4 で速度を変更できます。Space キーまたは「ポーズ」で一時停止します。イベントが発生したら選択肢を選びます。
- 閉店精算から翌日の準備へ進み、7日目の精算後に総括を確認できます。タイトルにはオートセーブと手動3スロットの読込ボタンがあります。

## 自動テスト

```bash
godot --headless --path game --script res://tests/run_day.gd
godot --headless --path game --script res://tests/run_campaign.gd
godot --headless --path game --script res://tests/run_ui.gd
```

Linux でユーザーデータの作成に失敗する場合は、書き込み可能な絶対パスを `XDG_DATA_HOME` に指定してください。通常プレイのセーブを引き継ぐには、起動時に同じディレクトリを使います。

Xvfb を使用できる Linux 環境では `tools/capture_phase3.sh` で、営業中と閉店精算の PNG を `reports/shots/` に出力できます。
