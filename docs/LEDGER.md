# 進行台帳 LEDGER（居酒屋経営シム）

運用：司令塔 Muse が各フェーズを検収し、次を発注する。自律完走モード（ユーザー指示 2026-11-22「自律的に進めて完走して」）— フェーズごとの承認待ちはしない。停止条件は (1) 課金・購入が発生する時、(2) 公開・商標など対外判断、(3) ユーザーの実機でしか確認できない事項、のみ。

## フェーズ一覧

| Phase | 内容 | 担当（モデル） | 成果物／完了マーカー | 状態 |
|---|---|---|---|---|
| 0 | 需要偵察（X検索） | Grok Build（X Premium Plus） | reports/RESEARCH_GROK.md | 完了・検収済み 2026-11-21 |
| 1 | DESIGN v0.1 | Muse（Muse Wonder） | docs/DESIGN.md | 完了・検収済み 2026-11-21 |
| 2 | エンジン試作：アイソメグリッド、A*＋混雑緩和、客／店員AI、時間進行、自動テスト | Codex（ベンダーバイナリ） | game/project.godot、reports/PHASE2_REPORT.md、テスト結果 | 発注中 |
| 2.5 | G1アート試作：店員1・客1・店内1画面（ドット絵） | Codex 画像生成（GPT Image 最新世代）＋ Muse 目視QA | assets/trial/ 一式 | 未着手（Phase 2 と並行可） |
| 3 | バーティカルスライス：7営業日、注文〜会計、日次精算、価格・簡易配置、イベント5種、セーブ | Codex（メイン）／ UI量産は Cursor Composer 2.5 | reports/PHASE3_REPORT.md、プレイ可能ビルド | 未着手 |
| 4 | 経営拡張：開発（組み合わせ発見）、採用・育成、レイアウト本格化、相性・図鑑 | Codex／Devin SWE-2 medium（チケット単位） | reports/PHASE4_REPORT.md | 未着手 |
| 5 | イベント量産・常連本格化・季節の入口・バランス（AI対AI検証） | Codex／Gemini 4 Neon（文案）＋ yomiyasu | reports/PHASE5_REPORT.md | 未着手 |
| 6 | アート量産・BGM/SE、最終バランス、Windows＋Web書き出し、最終検収 | Codex 画像生成／Suno Pro（ユーザーアカウント、要操作確認） | 配布ビルド、reports/FINAL_REPORT.md | 未着手 |

## 検収済み
- Phase 0/1：2026-11-21、司令塔が原物を照合して PASS。

## 中断・復旧記録
- 2026-11-22 01:38頃：Phase 2 の Codex セッションが VM ランタイム再起動で切断。成果物は残存（エンジン実装＋日次シミュレーションテスト、8シード PASS）。未完は混雑ケース1件の FAIL 対応と PHASE2_REPORT.md。司令塔がチェックポイントをコミットし、継続発注で再開した。

## チェックバック
- Phase 2：Codex セッション起動 2026-11-22 01:37頃（バックグラウンド exec、ログ reports/phase2_codex.log）。初回チェックは cron `izakaya-phase2-check-1`（2026-11-22 02:49 JST頃）。
