# 居酒屋ほろよい堂

Godot 4.7.2 で動く居酒屋経営ゲームです。30日間で評判の星3を目指します。

```bash
godot --path game
```

エディターから起動する場合は `game/project.godot` を開いて F5 を押します。

- 開店準備では価格の変更、メニューの購入、1日1回の試作ができます。「採用・育成」では求人の能力と時給を比べて最大8名まで雇えます。
- 「配置」では家具を選び、緑のマスをクリックします。座敷席は評判が星2に達すると購入できます。家具の購入と撤去は取り消せます。設備の強化条件は設備名の下に表示されます。
- 営業中は ×1／×2／×4 で速度を変更できます。Space キーまたは「ポーズ」で一時停止します。料理と酒を同じ注文で提供すると、組み合わせによっては客が相性を話します。見つけた組み合わせは閉店後に「図鑑」で確認できます。
- 7日目に中間報告、30日目に家賃と月間収支を確認できます。タイトルからオートセーブと手動3スロットを読み込めます。

## 自動テスト

```bash
godot --headless --path game --script res://tests/run_day.gd
godot --headless --path game --script res://tests/run_campaign.gd
godot --headless --path game --script res://tests/run_ui.gd
godot --headless --path game --script res://tests/run_phase4.gd
```

Linux でユーザーデータの作成に失敗する場合は、書き込み可能な絶対パスを `XDG_DATA_HOME` に指定してください。通常プレイのセーブを引き継ぐには、起動時に同じディレクトリを使います。

Xvfb を使用できる Linux 環境では `tools/capture_phase3.sh` で、営業中と閉店精算の PNG を `reports/shots/` に出力できます。
