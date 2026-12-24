# 変更履歴

[English](CHANGELOG.md) | 日本語

## Unreleased

- 追加: 設定ファイルの知らないキーが既知のキーに近いとき、サブコマンドの打ち間違いと同じように、そのキーを示すようにしました（`unknown key: clipbord (did you mean clipboard?)`。コピー時の標準エラーと `oops doctor` に表示されます）。近いキーが無いときの警告はこれまでどおりです（[#145](https://github.com/ysb3996-blip/oops/issues/145)）。[@MentalOfCrow](https://github.com/MentalOfCrow) さんによる貢献（[#178](https://github.com/ysb3996-blip/oops/pull/178)）。
- 修正: クリップボードの道具が無いときや、OSC 52 で端末に書き込めないとき、エラーで `oops --print` を案内するようにしました（[#60](https://github.com/ysb3996-blip/oops/issues/60)）。[@victorhobdev](https://github.com/victorhobdev) さんによる貢献（[#168](https://github.com/ysb3996-blip/oops/pull/168)）。
- 追加: 設定の `github_collapse_lines` で、`--github` が出力を `<details>` に折りたたむ行数を変えられるようにしました。`0` なら常時折りたたみ、`false` なら折りたたみません（標準は 30）（[#89](https://github.com/ysb3996-blip/oops/issues/89)）。

## 0.10.0 - 2026-12-24
- 追加: `--all-tabs` を付けた `oops pick` と `oops grep` が、開発サーバーのように別のタブでまだ動いているコマンドも探すようになりました。止めずにエラーをコピーできます。終了コードの代わりに `running` と付きます。出力の末尾 256 KB を約 1 秒ごとに保存します。`oops`・`N`・`-n`・`err` は、これまでどおり動いているコマンドを飛ばします。更新前から開いているタブは、開き直す必要があります（[#175](https://github.com/ysb3996-blip/oops/issues/175)）。[@isizono](https://github.com/isizono) さんの提案（[#158](https://github.com/ysb3996-blip/oops/discussions/158)）。
- 追加: `oops --json`: 各項目に `running` を足しました。まだ終わっていないコマンドは `true` で、`exit` と `ended_at` は `null` です（[#175](https://github.com/ysb3996-blip/oops/issues/175)）。
- 追加: `oops doctor` が `oops --gist` を使えるかどうかを表示するようにしました（`gist: gh 2.103.3`、または `gist: gh not found (needed for --gist: https://cli.github.com)`）。GitHub に接続することになるため、`gh` がログイン済みかどうかは確かめません（[#87](https://github.com/ysb3996-blip/oops/issues/87)）。[@MentalOfCrow](https://github.com/MentalOfCrow) さんによる貢献（[#179](https://github.com/ysb3996-blip/oops/pull/179)）。
- 追加: `init`・`doctor`・`pause`・`resume`・`status`・`clear` の後ろに `-h` か `--help` だけを付けると、そのサブコマンドの使い方を標準出力に表示し、終了コード 0 で終わるようにしました（[#143](https://github.com/ysb3996-blip/oops/issues/143)）。[@lejeprince](https://github.com/lejeprince) さんによる貢献（[#177](https://github.com/ysb3996-blip/oops/pull/177)）。
- 修正: 設定ファイルの `replace:` に `"": laptop` や `~: laptop` のような空のキーがあるとき、警告を出してそのキーを使わないようにしました（`oops: warning: blank replace key ignored`。`oops doctor` にも表示されます）。これまでは何も言わずに捨てられ、`oops doctor` は設定を (ok) と表示していました（[#155](https://github.com/ysb3996-blip/oops/issues/155)）。[@MentalOfCrow](https://github.com/MentalOfCrow) さんによる貢献（[#160](https://github.com/ysb3996-blip/oops/pull/160)）。

## 0.9.2 - 2026-12-20

- 追加: `oops --json`: 各項目の `secrets_masked` はコマンドと出力でマスクした秘密情報の件数です。`--show-secrets` を指定すると常に `0` になります（[#91](https://github.com/ysb3996-blip/oops/issues/91)）。[@victorhobdev](https://github.com/victorhobdev) さんによる貢献（[#167](https://github.com/ysb3996-blip/oops/pull/167)）。
- 修正: `oops init` に未対応のシェル名を渡したとき、名前を引用符で囲み、制御文字をエスケープして端末にそのまま表示するようにしました（[#156](https://github.com/ysb3996-blip/oops/issues/156)）。[@victorhobdev](https://github.com/victorhobdev) さんによる貢献（[#163](https://github.com/ysb3996-blip/oops/pull/163)）。
- 修正: 知らないコマンド、余分な引数、オプションの誤り（知らないオプションなど）、`grep` で見つからなかった文字列のメッセージで、`oops init` と同じく、打たれた文字を引用符で囲み、制御文字をエスケープして表示するようにしました。引数に含まれるエスケープシーケンスが端末に届かなくなります（`oops: unknown command: "\e[31mclera"`）（[#164](https://github.com/ysb3996-blip/oops/issues/164)）。[@Moaz-Khur](https://github.com/Moaz-Khur) さんによる貢献（[#166](https://github.com/ysb3996-blip/oops/pull/166)）。
- 修正: `oops doctor` が表示する内容（`.status` ファイル、設定とその警告、環境変数の値）に含まれる制御文字を、`\e[31m` のようにエスケープして表示するようにしました。エスケープシーケンスが端末に届かなくなります。また、`.status` ファイルが正しい UTF-8 でないときに、エラーで止まらなくなりました。
- 修正: 設定ファイルの `secrets:` に `x*` のような空の文字列にもマッチするパターンがあるとき、警告を出してそのパターンを使わないようにしました（`oops: warning: secret pattern "x*" matches empty text; ignored`。`oops doctor` にも表示されます）。これまではコピーした文字列の文字と文字の間の空の位置がすべて伏せられていました（[#144](https://github.com/ysb3996-blip/oops/issues/144)）。[@MentalOfCrow](https://github.com/MentalOfCrow) さんによる貢献（[#151](https://github.com/ysb3996-blip/oops/pull/151)）。
- 修正: `(?=a)` や `\b` のように幅ゼロの位置にだけマッチする `secrets:` のパターンが、コピーした文字列の文字と文字の間に `[secret]` を入れたり、その位置を伏せた件数に数えたりしないようにしました（[#154](https://github.com/ysb3996-blip/oops/issues/154)）。
- 修正: `oops $'\xff\xfe'` のように UTF-8 として正しくない引数を渡したとき、Ruby のバックトレースではなく使い方のエラー（`oops: argument is not valid UTF-8: "\xFF\xFE"`、終了コード 2）を返すようにしました（[#142](https://github.com/ysb3996-blip/oops/issues/142)）。[@MentalOfCrow](https://github.com/MentalOfCrow) さんによる貢献（[#152](https://github.com/ysb3996-blip/oops/pull/152)）。
- 修正: `oops clera --dry-run` のように、打ち間違えたサブコマンドの後ろに本来のサブコマンドのオプションが続くとき、`oops: invalid option: --dry-run` ではなく打ち間違えたコマンドのほうを伝えるようにしました（`oops: unknown command: "clera" (did you mean clear?)`）。`oops err --head 20` のように既知の語や数の後ろでは、これまでどおり知らないオプションとして伝えます（[#147](https://github.com/ysb3996-blip/oops/issues/147)）。

## 0.9.1 - 2026-12-12

- 追加: サブコマンドを打ち間違えたとき、`oops: unknown command: stauts (did you mean status?)` のように近い名前を示すようにしました（[#90](https://github.com/ysb3996-blip/oops/issues/90)）。近い名前が無いときのメッセージは変わりません。[@isizono](https://github.com/isizono) さんによる貢献（[#141](https://github.com/ysb3996-blip/oops/pull/141)）。
- 修正: 旧形式の Notion インテグレーショントークン（`secret_` に続く 43 文字の英数字）を、記録されたコマンドと出力でマスクするようにしました（[#15](https://github.com/ysb3996-blip/oops/issues/15)）。[@NginxL](https://github.com/NginxL) さんによる貢献（[#135](https://github.com/ysb3996-blip/oops/pull/135)）。

## 0.9.0 - 2026-12-07

- 追加: `--all-tabs` で、このタブだけでなく、開いている・閉じたすべてのタブのコマンドから探せるようにしました。`oops`・`N`・`-n`・`err`・`pick`・`grep` と併用でき、oops が記録していないシェルでも、このタブが一時停止中でも使えます。`pick` では、各行にディレクトリと、今日以外なら日付も出ます。
- 追加: `oops clear --dry-run` で、消す予定のもの（閉じたタブのログ。`--all` 付きなら今のタブのログも）を表示するだけで、何も消さないようにしました（[#88](https://github.com/ysb3996-blip/oops/issues/88)）。[@Beehtrix](https://github.com/Beehtrix) さんによる貢献（[#133](https://github.com/ysb3996-blip/oops/pull/133)）。

## 0.8.2 - 2026-11-28

- 追加: `--print` のとき、1 件以上マスクしたら `oops: N secrets masked` を標準エラーに出すようにしました。標準出力を別のファイルやパイプに流しても、この知らせが残ります（[#61](https://github.com/ysb3996-blip/oops/issues/61)）。標準出力は変わりません。[@jay23606](https://github.com/jay23606) さんによる貢献（[#128](https://github.com/ysb3996-blip/oops/pull/128)）。

## 0.8.1 - 2026-11-23

- 修正: Discord の従来の 3 部構成の bot トークンを、記録されたコマンドと出力でマスクするようにしました（[#15](https://github.com/ysb3996-blip/oops/issues/15)）。[@jdotc1](https://github.com/jdotc1) さんによる貢献（[#121](https://github.com/ysb3996-blip/oops/pull/121)）。
- 修正: Supabase のサーバー専用 API キー（`sb_secret_`）を、記録されたコマンドと出力でマスクするようにしました。公開用キー（`sb_publishable_`）はマスクしません（[#15](https://github.com/ysb3996-blip/oops/issues/15)）。[@jdotc1](https://github.com/jdotc1) さんによる貢献（[#125](https://github.com/ysb3996-blip/oops/pull/125)）。
- 修正: `ghp_"..."` のようにシェルの引用符やバックスラッシュで途中が区切られたトークンを、記録されたコマンド行でもマスクするようにしました。その語は `[secret]` になり、前の `NAME=` や `--flag=` と、後ろの `;` `&` `|` `)` は残ります（[#123](https://github.com/ysb3996-blip/oops/issues/123)）。
- 修正: Notion のインテグレーショントークン（`ntn_`）を、記録されたコマンドと出力でマスクするようにしました（[#15](https://github.com/ysb3996-blip/oops/issues/15)）。[@jdotc1](https://github.com/jdotc1) さんによる貢献（[#117](https://github.com/ysb3996-blip/oops/pull/117)）。
- 修正: Linear の個人用 API キー（`lin_api_`）を、記録されたコマンドと出力でマスクするようにしました（[#15](https://github.com/ysb3996-blip/oops/issues/15)）。[@jdotc1](https://github.com/jdotc1) さんによる貢献（[#118](https://github.com/ysb3996-blip/oops/pull/118)）。
- 修正: `oops` と `oops --gist` が表示する報告の行で、件数が 1 のときに "1 lines"・"1 secrets masked" と複数形になっていたのを "1 line"・"1 secret masked" に直しました（[#86](https://github.com/ysb3996-blip/oops/issues/86)）。[@isizono](https://github.com/isizono) さんによる貢献（[#119](https://github.com/ysb3996-blip/oops/pull/119)）。

## 0.8.0 - 2026-11-15

- 追加: `oops grep TEXT` で、コマンドか出力に `TEXT` を含む直近のコマンドをコピーできるようにしました（文字はそのまま比べ、大文字小文字と出力の色は無視）。`oops pick` の 10 件より前のコマンドも探せます。`-n N` で一致した直近 N 件、`--pick` で一致したものを並べて選べ、ほかのオプションは `oops N` と同じように使えます（[#112](https://github.com/ysb3996-blip/oops/issues/112)）。
- 修正: Sentry の組織認証トークン（`sntrys_`）を、記録されたコマンドと出力でマスクするようにしました（[#15](https://github.com/ysb3996-blip/oops/issues/15)）。[@jdotc1](https://github.com/jdotc1) さんによる貢献（[#115](https://github.com/ysb3996-blip/oops/pull/115)）。
- 修正: Shopify のアクセストークン（`shpat_`、`shpca_`、`shppa_`）を、記録されたコマンドと出力でマスクするようにしました（[#15](https://github.com/ysb3996-blip/oops/issues/15)）。[@jdotc1](https://github.com/jdotc1) さんによる貢献（[#114](https://github.com/ysb3996-blip/oops/pull/114)）。
- 修正: Hugging Face の `hf_` アクセストークンを、記録されたコマンドと出力でマスクするようにしました（[#15](https://github.com/ysb3996-blip/oops/issues/15)）。[@jdotc1](https://github.com/jdotc1) さんによる貢献（[#101](https://github.com/ysb3996-blip/oops/pull/101)）。
- 修正: SendGrid API キーを、記録されたコマンドと出力でマスクするようにしました（[#15](https://github.com/ysb3996-blip/oops/issues/15)）。[@jdotc1](https://github.com/jdotc1) さんによる貢献（[#102](https://github.com/ysb3996-blip/oops/pull/102)）。

## 0.7.0 - 2026-11-13

- 追加: `oops pick` で、このタブの直近 10 コマンドを番号付き（マスク済みのコマンド・終了コード・行数・開始時刻）で並べ、打った番号のものをコピーできるようにしました。番号は 1 つ、複数（`1 3`）、範囲（`2-4`）で打てます。`-n N` で N 件並べ、整形のオプション・`--print`・`--json`・`--gist` は `oops N` と同じように使えます。一覧とプロンプトは標準エラーに出ます（[#41](https://github.com/ysb3996-blip/oops/issues/41)）。
- 追加: fish で、fisher（`fisher install ysb3996-blip/oops`）から oops のフックを入れられるようにしました。`conf.d/` のプラグインのファイルは、`config.fish` が oops の Ruby を `PATH` に通し終わる最初のプロンプトまで待ってから動き、`oops` が入っていなければメッセージを出して何もしません（[#49](https://github.com/ysb3996-blip/oops/issues/49)）。
- 修正: `oops doctor` がシェルのバージョンを出すようになりました（`shell: zsh 5.9`）。バージョンはシェルが export しない `ZSH_VERSION` / `BASH_VERSION` から読んでいたため、いつも抜けていました。初期化のスニペットが export するように直しています（[#96](https://github.com/ysb3996-blip/oops/issues/96)）。[@wolf4032](https://github.com/wolf4032) さんの報告（[#93](https://github.com/ysb3996-blip/oops/pull/93)）。開いているタブは `exec $SHELL` か新しいタブで反映されます。
- 修正: DigitalOcean API トークンを、記録されたコマンドと出力でマスクするようにしました（[#15](https://github.com/ysb3996-blip/oops/issues/15)）。[@jdotc1](https://github.com/jdotc1) さんによる貢献（[#103](https://github.com/ysb3996-blip/oops/pull/103)）。

## 0.6.0 - 2026-11-10

- 追加: `--gist` で、整えた文字列を GitHub CLI（`gh gist create`）経由で secret gist に上げ、その URL をコピーします。秘密情報は必ずマスクし、`--show-secrets`・`--print`・`--json` との併用は使い方の誤りになります（[#44](https://github.com/ysb3996-blip/oops/issues/44)）。
- ドキュメント: README にトラブルシューティングの節を足しました。`oops doctor` のよく出る行の意味と、それぞれの対処を書いています（[#92](https://github.com/ysb3996-blip/oops/issues/92)）。[@wolf4032](https://github.com/wolf4032) さんによる貢献（[#93](https://github.com/ysb3996-blip/oops/pull/93)）。
- ドキュメント: README に Codex CLI から oops を使う方法を書きました。`AGENTS.md` に足す数行があれば、名指ししなくても Codex が失敗したコマンドを読みます。

## 0.5.0 - 2026-11-07

- 追加: `--json` で、選んだコマンドを JSON の配列（コマンド・ディレクトリ・終了コード・開始と終了の時刻・出力）として標準出力へ書き出せるようにしました。クリップボードと同じように整えてマスクします。スクリプトやエージェント向けです（[#43](https://github.com/ysb3996-blip/oops/issues/43)）。
- 削除: `--tail N` と `--head N` オプションを消しました。[#30](https://github.com/ysb3996-blip/oops/issues/30) で残してほしいという声はありませんでした。長い出力を短くするときは macOS なら `oops -p | tail -n 50 | pbcopy` のようにパイプでつないでください。
- 追加: このリポジトリに Claude Code のプラグインを置きました。`/plugin install oops --marketplace ysb3996-blip/oops` で入れると `/oops:err` が使え、そのタブで最後に失敗したコマンドを会話に入れます。直前に失敗したコマンドについて聞くと、Claude Code が自分から使います。README の「AI コーディングエージェントと使う」を参照してください。

## 0.4.1 - 2026-11-04

- 修正: 閉じたタブのプロセス番号が別のプロセスに使い回されると、そのログがいつまでも消えなかった問題を直しました。ログに最後に書き込まれた後に起動したプロセスは、そのログを書いたタブではないと判断します（[#58](https://github.com/ysb3996-blip/oops/issues/58)）。
- 変更: 開いたままのタブも、`retention_days` より古いコマンドを自分のログから落とすようにしました。確かめるのはコマンドが終わったとき（1 時間に 1 回まで）です（[#59](https://github.com/ysb3996-blip/oops/issues/59)）。
- Ghostty 上の bash: Ghostty が外側のシェルにシェル統合を入れていた場合、記録される側のシェルでもう一度読み込むようにしました。zsh と fish はすでにそうしていました。README で bash の人に頼んでいた 1 行は、この場合は要りません（[#50](https://github.com/ysb3996-blip/oops/issues/50)）。
- 変更: 全画面アプリの出力の代わりに入る 1 行に、コマンド名を入れるようにしました。1 行に 1 コマンドのときだけで、たとえばページャーを通した `git log` なら `[git: full-screen output omitted]` です（[#45](https://github.com/ysb3996-blip/oops/issues/45)）。

## 0.4.0 - 2026-11-03

- `--print` / `-p` を追加。クリップボードの代わりに整形したテキストを標準出力へ書き出し、SSH 先・コンテナ・スクリプトからパイプできるようにします（[#40](https://github.com/ysb3996-blip/oops/issues/40)）。[@ShahadatTest](https://github.com/ShahadatTest) さんによる貢献（[#52](https://github.com/ysb3996-blip/oops/pull/52)）。

## 0.3.0 - 2026-11-02

- `oops clear` で閉じたタブのログを削除できます。`oops clear --all` は今のタブのログも空にします（[#42](https://github.com/ysb3996-blip/oops/issues/42)）。
- 変更: 閉じたタブのログは、最後のコマンドから 7 日たつと、タブが記録を始めるときに削除されるようになりました。日数は設定の `retention_days` で変えられます。`retention_days: false` にすると、50 MB の上限までは残ります（[#42](https://github.com/ysb3996-blip/oops/issues/42)）。
- fish に対応しました。`~/.config/fish/config.fish` に `oops init fish | source` を足します（[#9](https://github.com/ysb3996-blip/oops/issues/9)）。
- zsh のプラグインマネージャー（antidote・zinit・Oh My Zsh など）向けに `oops.plugin.zsh` を追加。clone したリポジトリの oops を動かすので、gem のインストールはいりません。
- Homebrew tap を用意しました: `brew install ysb3996-blip/oops/oops`。Homebrew の Ruby で oops を動かします。

## 0.2.0 - 2026-11-01

- `oops status` を追加。`recording`・`paused`・`off` のどれかを 1 行で出力し、記録中のときだけ終了コード 0 を返します。プロンプトやスクリプトから、このシェルが記録されているか確認できます。
- `--time` オプションを追加。各 `$ コマンド` の前に開始時刻（ローカル時刻）を `# 2026-10-31 19:30:09 +09:00` の行として入れ、`--github` の要約にも足します。
- `--output-only` オプションを追加。`$ コマンド` の行を省き、出力と `(exit N)` だけをコピーします。
- `oops` と `oops err` に `-n N` オプションを追加。`oops -n 3` は `oops 3` と同じで、`oops err -n 2` は直近の失敗した 2 コマンドを（成功したコマンドは飛ばして）古い順にコピーします。[@ricky9408](https://github.com/ricky9408) さんによる貢献（[#22](https://github.com/ysb3996-blip/oops/pull/22)）。
- メールアドレスのマスクが、`/opt/homebrew/opt/mysql@8.4` や `go@1.27` のような版付きの名前を伏せないように修正。ドメインの最後の部分が、実際のトップレベルドメインのように英字のときだけ伏せます（[#24](https://github.com/ysb3996-blip/oops/issues/24)）。

## 0.1.0 - 2026-10-30

最初のバージョン。

- `oops`、`oops N`、`oops err` で、直前のコマンドとその出力を Markdown のコードブロックとしてクリップボードにコピーする。
- `--github`、`--tail`、`--head`、`--show-secrets` オプション。
- 秘密情報（トークン、鍵、メールアドレス、URL 中の認証情報、公開 IPv4 アドレス、コマンドラインオプションで渡されたパスワード）は、出力だけでなくコマンドラインでも、標準でマスクされる。
- 置換テーブル、追加の秘密情報パターン、クリップボードの上書きを持つ設定ファイル。
- `oops init zsh|bash` による zsh と bash への対応。小さな pty 中継（`oops record`）で記録する。
- `oops pause`、`oops resume`、`oops doctor`。
