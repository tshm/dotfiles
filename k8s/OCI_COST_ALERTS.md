# OCI 月額コスト・アラート調査

**調査日:** 2026-09-21（Oracle の一次資料および OCI CLI リファレンスのみ）
**結論:** 月額の固定金額を超過した後の通知も、月末の予測金額が固定金額を超える前の通知も、**OCI Budgets の `AlertRule`** で直接設定できる。`ACTUAL`/`FORECAST` と `ABSOLUTE` の組合せを使う。Cost Analysis / Usage API は分析・取得用であり、通知を直接作成しない。Monitoring alarm をコスト判定に使うなら、Usage API を定期実行してカスタム・メトリックを投稿する実装が別途必要である。

## 推奨する直接の方法: OCI Budgets

Budgets は支出を止めるハード制限ではなく **soft limit** である。予算の対象はコンパートメント（ルートを含み、子コンパートメントも含む）またはタグである。予算リソース自体は常にテナンシーのルート・コンパートメントに作成されるため、対象の子コンパートメントだけに権限があっても作成できない。必要な最小 IAM 権限は `use usage-budgets in tenancy`、作成・削除まで行う場合は `manage usage-budgets in tenancy` である。[Budgets 概要](https://docs.oracle.com/en-us/iaas/Content/Billing/Concepts/budgetsoverview.htm)

### できる通知

| 要件 | `AlertRule` の設定 | 結果 |
| --- | --- | --- |
| 月内の実績が固定額に達したら通知 | `--type ACTUAL --threshold-type ABSOLUTE --threshold <金額>` | 顧客レート・カード通貨の実績支出で通知する。 |
| 月末予測が固定額に達しそうなら事前通知 | `--type FORECAST --threshold-type ABSOLUTE --threshold <金額>` | 予測支出で通知する。月額予算より低い金額を指定すれば、予算額到達前の通知になる。 |
| 予算額の割合で通知 | `--threshold-type PERCENTAGE --threshold <割合>` と上記の `ACTUAL` または `FORECAST` | 例: `80` は予算の 80%。0 より大きく、最大 `10000`、小数第 2 位まで。 |

`--type` の有効値は `ACTUAL`（実績使用量）と `FORECAST`（予測使用量）、`--threshold-type` の有効値は `ABSOLUTE` と `PERCENTAGE` である。`ABSOLUTE` は整数部最大 12 桁・小数第 2 位まで、`PERCENTAGE` は最大 `10000`・小数第 2 位までである。[`oci budgets budget alert-rule create`](https://docs.oracle.com/en-us/iaas/tools/oci-cli/latest/oci_cli_docs/cmdref/budgets/budget/alert-rule/create.html)

通知先は email アドレスの区切りリストで、区切り文字はカンマ、空白、TAB、セミコロンを使用できる。カスタム本文（`--message`、最大 1,000 文字）も設定できる。Budgets の直接アラートはメール通知であり、Monitoring の Notifications topic や Stream を宛先にする仕組みではない。[`AlertRule.recipients`](https://docs.oracle.com/en-us/iaas/tools/python/latest/api/budget/models/oci.budget.models.AlertRule.html) · [アラート・ルール作成](https://docs.oracle.com/en-us/iaas/Content/Billing/Tasks/create-alert-rule.htm)

### スコープと月額予算の制約

- CLI の予算作成は `--amount`（レート・カード通貨）、`--compartment-id`、`--reset-period MONTHLY` を必要とする。月次リセットの有効値は現在 `MONTHLY` だけである。[`oci budgets budget budget create`](https://docs.oracle.com/en-us/iaas/tools/oci-cli/latest/oci_cli_docs/cmdref/budgets/budget/budget/create.html)
- `--target-type` は `COMPARTMENT` または `TAG`。`COMPARTMENT` の `--targets` はコンパートメント OCID、`TAG` は `namespace.key.value` 形式の**コスト追跡タグ**である。現行 CLI リファレンスでは targets 配列はちょうど 1 項目にする必要がある。旧 `--target-compartment-id` は deprecated。
- タグに後から付けても、そのタグのコストは過去に遡って計上されない。[Cost Analysis](https://docs.oracle.com/en-us/iaas/Content/Billing/Concepts/costanalysisoverview.htm)
- **評価周期の資料差異:** Budgets 概要は「すべての予算アラートを 24 時間ごとに評価する」とする一方、アラート・ルール作成ガイドは `FORECAST` を少なくとも 3 日の消費後に**毎時**評価すると明記する。`ACTUAL` は前者に従い日次、`FORECAST` は後者に従い毎時と期待できるが、いずれも遅延や再評価を前提にし、即時の遮断・分単位のしきい値監視には使わない。予測式は `(Actual Spend / 予算期間開始からの処理日数) × 予算期間日数` の線形外挿である。[Budgets 概要](https://docs.oracle.com/en-us/iaas/Content/Billing/Concepts/budgetsoverview.htm) · [アラート・ルール作成](https://docs.oracle.com/en-us/iaas/Content/Billing/Tasks/create-alert-rule.htm)
- 予測は過去の傾向に基づく見積りであり、実際のコストと異なり得る。Cost Analysis の予測は指数平滑化を使い、日次には 10 日、月次には 3 か月の履歴が必要である。これは予測しきい値を安全制御や請求額確定と扱わない理由である。[Cost Analysis の予測](https://docs.oracle.com/en-us/iaas/Content/Billing/Concepts/costanalysisoverview.htm#forecasting_costs)

## 最小 CLI 例（安全なプレースホルダーのみ）

以下は作成操作である。OCI CLI の認証設定と上記 IAM 権限が必要で、変数は実行環境でのみ設定する。実在する OCID、メールアドレス、資格情報はこのリポジトリーに保存しない。

### 1. 対象コンパートメントの月額予算を作成

```bash
BUDGET_ID=$(oci budgets budget budget create \
  --compartment-id "$TENANCY_OCID" \
  --amount "<MONTHLY_BUDGET_AMOUNT>" \
  --reset-period MONTHLY \
  --target-type COMPARTMENT \
  --targets '["<TARGET_COMPARTMENT_OCID>"]' \
  --display-name "monthly-cost-budget" \
  --query 'data.id' --raw-output)
```

`--compartment-id` は予算リソースを置くルート（テナンシー）コンパートメント、`--targets` は追跡する対象である。タグ対象なら `--target-type TAG --targets '["<TAG_NAMESPACE>.<TAG_KEY>.<TAG_VALUE>"]'` に置き換える。

### 2. 実績が固定月額に達したらメール

```bash
oci budgets budget alert-rule create \
  --budget-id "$BUDGET_ID" \
  --display-name "actual-monthly-spend" \
  --type ACTUAL \
  --threshold-type ABSOLUTE \
  --threshold "<ACTUAL_COST_LIMIT>" \
  --recipients "alerts@example.invalid" \
  --message "Actual monthly spend reached the configured limit."
```

### 3. 月末予測が固定月額に届く前にメール

```bash
oci budgets budget alert-rule create \
  --budget-id "$BUDGET_ID" \
  --display-name "forecast-monthly-spend" \
  --type FORECAST \
  --threshold-type ABSOLUTE \
  --threshold "<FORECAST_EARLY_WARNING_LIMIT>" \
  --recipients "alerts@example.invalid" \
  --message "Forecast monthly spend reached the early-warning limit."
```

複数の受信者は、例として `alerts@example.invalid;owners@example.invalid` のように区切る。予算額の 80% を実績または予測で受けたい場合だけ、`--threshold-type PERCENTAGE --threshold 80` を用いる。

## Cost Analysis / Usage API: 分析・独自ポーリング用

Cost Analysis は支出を可視化するツールで、データ反映には最大 48 時間かかる。Usage API の CLI は `oci usage-api usage-summary request-summarized-usages` であり、コストを取得するには `--query-type COST`、集計粒度は `HOURLY`、`DAILY`、`MONTHLY`（`TOTAL` は未サポート）を指定する。`--forecast` は Usage API の Forecast オブジェクトを受け取る。[Cost Analysis](https://docs.oracle.com/en-us/iaas/Content/Billing/Concepts/costanalysisoverview.htm) · [`request-summarized-usages`](https://docs.oracle.com/en-us/iaas/tools/oci-cli/latest/oci_cli_docs/cmdref/usage-api/usage-summary/request-summarized-usages.html)

```bash
oci usage-api usage-summary request-summarized-usages \
  --tenant-id "$TENANCY_OCID" \
  --time-usage-started '<USAGE_START_RFC3339_UTC>' \
  --time-usage-ended '<USAGE_END_RFC3339_UTC>' \
  --granularity DAILY \
  --query-type COST \
  --forecast '{"forecastType":"BASIC","timeForecastStarted":"<FORECAST_START_RFC3339_UTC>","timeForecastEnded":"<FORECAST_END_RFC3339_UTC>"}'
```

Usage API の `BASIC` 予測は ETS（指数平滑化）で、同等の過去期間から将来の使用量またはコストを投影する。`timeForecastEnded` は必須、`timeForecastStarted` を省略すると UTC-1 になる。[Usage API `Forecast`](https://docs.oracle.com/en-us/iaas/tools/python/latest/api/usage_api/models/oci.usage_api.models.Forecast.html)

このコマンドは結果を返すだけで、しきい値・宛先・通知を作成しない。月額の共通予算通知には上記 Budgets を使う。Usage API は「サービス別、リージョン別など独自の集計条件で独自の金額しきい値が必要」な場合にだけ、ポーリング実装のデータ源にする。

## Monitoring alarm を使う場合（直接機能ではない）

Monitoring alarm はメトリックの MQL 条件を評価し、Notifications topic または Streaming を宛先にできる。アラーム作成には `oci monitoring alarm create`、少なくとも `--compartment-id`、`--metric-compartment-id`、`--namespace`、`--query-text`、`--destinations`、`--display-name`、`--is-enabled`、`--severity` が必要である。`--destinations` は Notifications / Streaming の OCID リストで、各対応サービスは 1 宛先までである。[Monitoring 概要](https://docs.oracle.com/en-us/iaas/Content/Monitoring/Concepts/monitoringoverview.htm) · [`oci monitoring alarm create`](https://docs.oracle.com/en-us/iaas/tools/oci-cli/latest/oci_cli_docs/cmdref/monitoring/alarm/create.html)

OCI の一次資料が示す構成は、Usage API の戻り値を定期取得して閾値判定または数値化し、`oci monitoring metric-data post` で**現在時刻近傍**のカスタム・メトリックを投稿してから、そのメトリックに Alarm を作る形である。これは Budgets の代替ではなく、Budgets で表せない集計・配送要件のためのカスタム実装である。[カスタム・メトリック](https://docs.oracle.com/en-us/iaas/Content/Monitoring/Tasks/publishingcustommetrics.htm) · [`oci monitoring metric-data post`](https://docs.oracle.com/en-us/iaas/tools/oci-cli/latest/oci_cli_docs/cmdref/monitoring/metric-data/post.html)

```bash
# 1) 独自ポーラーが算出した金額を Monitoring に投稿する。
#    JSON の必須形は CLI に生成させ、実在の値は安全な実行環境でのみ埋める。
oci monitoring metric-data post --generate-param-json-input metric-data

# 2) そのカスタム namespace / metric を MQL で監視する。
oci monitoring alarm create \
  --compartment-id "$ALARM_COMPARTMENT_OCID" \
  --metric-compartment-id "$METRIC_COMPARTMENT_OCID" \
  --namespace '<CUSTOM_NAMESPACE>' \
  --query-text '<METRIC_NAME>[1m].mean() > <COST_LIMIT>' \
  --destinations '["<NOTIFICATION_TOPIC_OCID>"]' \
  --display-name 'custom-cost-threshold' \
  --is-enabled true \
  --severity WARNING
```

カスタム・メトリックの投稿時刻は過去 2 時間未満かつ未来 10 分未満でなければならない。したがって Usage API / Cost Analysis の遅延データを「今月の確定額」や即時アラームと誤認してはならない。なお Monitoring はアラームを毎分評価するが、これは投稿済みのメトリックに対してであり、Budgets の 24 時間評価を速くするものではない。[`metric-data post`](https://docs.oracle.com/en-us/iaas/tools/oci-cli/latest/oci_cli_docs/cmdref/monitoring/metric-data/post.html) · [Monitoring 概要](https://docs.oracle.com/en-us/iaas/Content/Monitoring/Concepts/monitoringoverview.htm)

## 運用上の判断

1. テナンシー、1 コンパートメント、または 1 コスト追跡タグの月額上限なら、**Budgets + `ACTUAL`/`FORECAST` の `ABSOLUTE` AlertRule** を使用する。追加ポーラーや Monitoring alarm は不要である。
2. 「予算額の前に通知」は、`FORECAST` の金額を予算額より低くするか、`PERCENTAGE` を 100 未満にする。予測が線形外挿で、少なくとも 3 日の消費を要することを受信者に明示する。
3. 複数サービス・複数タグの独自合算、メール以外の配送、あるいは Budgets より細かい評価周期が必須なら、Usage API + カスタム・メトリック + Monitoring alarm を実装する。ただしこれは遅延、予測誤差、IAM、ポーラーの運用責任を増やす。
