<div align="center">

<img src="assets/icon.png" width="128" alt="PokeTokenBar アイコン">

# PokeTokenBar

**あなたのAIコーディングトークンを、ポケモンに — メニューバーで。**

[![Release](https://img.shields.io/github/v/release/w8385/PokeTokenBar-yp?color=444d56&label=release)](https://github.com/w8385/PokeTokenBar-yp/releases)
[![macOS](https://img.shields.io/badge/macOS-14%2B-0969da)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6-f05138)](https://swift.org)
[![License](https://img.shields.io/badge/license-MIT-3fb950)](LICENSE)
[![Sponsor](https://img.shields.io/badge/Sponsor-%E2%99%A5-ea4aaa?logo=githubsponsors&logoColor=white)](https://github.com/sponsors/chattymin)

<a href="https://trendshift.io/repositories/84522?utm_source=repository-badge&amp;utm_medium=badge&amp;utm_campaign=badge-repository-84522" target="_blank" rel="noopener noreferrer"><img src="https://trendshift.io/api/badge/repositories/84522" alt="chattymin%2FPokeTokenBar | Trendshift" width="250" height="55"/></a>
<a href="https://trendshift.io/repositories/84522?utm_source=trendshift-badge&amp;utm_medium=badge&amp;utm_campaign=badge-trendshift-84522" target="_blank" rel="noopener noreferrer"><img src="https://trendshift.io/api/badge/trendshift/repositories/84522/daily?language=Swift" alt="chattymin%2FPokeTokenBar | Trendshift" width="250" height="55"/></a>


[English](README.md) · [한국어](README.ko.md) · **日本語**

</div>

> [!NOTE]
> **PokeTokenBar-yp は [chattymin/PokeTokenBar](https://github.com/chattymin/PokeTokenBar)（MIT）の非公式フォークです。** 図鑑を #1025 まで広げ、[YPoke](bot/README.md) Slack 対戦ボットを追加しています。[このフォークのリリース](https://github.com/w8385/PokeTokenBar-yp/releases)から入手してください。元のプロジェクトとは無関係で、サポート対象外です。

PokeTokenBar は、あなたがすでに使っている AI コーディングトークン（Claude Code・Codex・Gemini CLI・Antigravity・OpenCode・Hermes Agent・Cursor・Grok CLI・Copilot CLI・Kiro CLI・Pi Agent・omp・omo・Aside・Kimi Code・Devin CLI）を、macOS メニューバーの中で育っていく **ポケモンのパートナー** に変えます。トークンを使うとタマゴが孵化し、実際の進化ラインに沿って進化し、最終進化後に図鑑へ卒業して、また新しいタマゴが始まります。パートナーの下には正確な使用量トラッカーがあります — 今日の使用量・コスト、公式の5時間／週間上限をローカルログから直接読み取ります。

> トークン使用量はローカルの Claude Code・Codex・Gemini CLI・Antigravity・OpenCode・Hermes Agent・Cursor・Grok CLI・Copilot CLI・Kiro CLI・Pi Agent・omp・omo・Aside・Kimi Code・Devin CLI データから直接読み取ります（`totalTokens` = input + output + cache、ローカル日付）— 外部 CLI 不要。非公式・非商用のポケモンファンプロジェクトです — [ライセンス & 免責](#ライセンス--免責) を参照。

## なぜ

- **開くのが楽しい使用量トラッカー。** 使用量がポケモンを育てます — 孵化し、進化し、卒業して図鑑を埋めます。色違い1匹が、また開く理由になります。
- 今日のトークン使用量とコストを一目で — ダッシュボードもブラウザタブも不要。
- 公式上限とリセットのカウントダウンを確認。OpenCode Go の利用枠と Grok CLI のサブスクリプションクレジットに対応し、対応する5時間ウィンドウには burn-rate 予測も表示します。

<div align="center">
<img src="assets/screenshot-home.png" width="420" alt="ポップオーバー ホーム — パートナー、今日のトークン、日別グラフ">
</div>

## しくみ

1. 🥚 **いつも通りコーディング。** Claude Code・Codex・Gemini CLI・Antigravity・OpenCode・Hermes Agent・Cursor・Grok CLI・Copilot CLI・Kiro CLI・Pi Agent・omp・omo・Aside・Kimi Code・Devin CLI で使うトークンがタマゴを温めます — 追加の操作は不要です。
2. 🐣 **孵化。** [PokéAPI](https://pokeapi.co/) の**第1〜9世代すべての進化系統（起点540種）**から、公式の捕獲率で重み付けされて生まれます — よくいるポケモンは頻繁に、伝説は約48回に1回。650番以降は Pokémon Showdown のアニメーションスプライトを使います。孵化したポケモンは育成中もすぐに **図鑑** に表示されます。孵化ごとに25種類のせいかくがひとつ決まり — **ごくまれな偶然で ✨ 色違いが生まれます**。
3. ⚡ **進化。** コーディングを続けると実際の進化ツリー（1/2/3段階、分岐）に沿って育ち、各段階で小さな演出が流れます。特殊な進化（マーイーカの本体を逆さにする、バルキーの3分岐、ピカチュウのようななつき進化など）は、アプリが確認できる条件に置き換えてあり、図鑑の詳細で元の条件・このアプリの条件を、ボックスの個体詳細で進捗を確認できます。昼と夜は実際の太陽ではなく、時計に合わせて10分ごとに入れ替わり（昼 :00〜:09、夜 :10〜:19、昼 :20〜:29 …）、条件には「今は昼 · 夜まで7分」のように表示されます。ホームには太陽と月が横切る小さなダイヤルがあり、今が昼か夜か、切り替わるまでの分数を表示します。進化できる状態なのに条件が満たされていないときは、足止めの理由ごとに1回、図鑑を確認するよう通知します。
4. 🎓 **卒業 & 収集。** 最終進化 + 閾値で **図鑑** に永久保存されます — レアなほど時間がかかり（ヘビーユーザーで ノーマル ≈3日 → 伝説 ≈24日）— 新しいタマゴが届きます。
5. 🍬 **上限を使い切ってごほうび。** 5時間または週間の使用量上限を使い切ると **ふしぎなアメ** がもらえます — 新しい **バッグ** タブから使って、いまのポケモンを育てましょう。
6. 🛒 **ショップで使う。** これまで使ったトークンがそのまま通貨です — 新しい **ショップ** タブで **ふしぎなアメ**、せいかくを選んだものに変える **ミント**、色違い確率を永続的に上げる **光るお守り**、いまのパートナーを手放してやり直すタマゴを購入できます。タマゴは3種類 — 通常の **ポケモンのタマゴ**、レア以上が確定で孵る **レアのタマゴ**、エピック以上が確定で孵る **エピックのタマゴ**。地方ごと（または全国）の **スカウトチケット** は、その地方のポケモンをランダムに10匹見せてくれるので、ほしいタマゴを自分で選べます。**ボール** はホームでパーティのポケモンが入っているボールの見た目を変えます。
7. 🔁 **同僚と交換する。** フレンドタブから、つながった同僚と卒業したポケモンを交換できます（相手はSlackで承諾）。ボックスの個体詳細から直接送ることもできます。**ミラクル交換** に出すと、対戦チャンネルで最初に自分のポケモンを選んだ同僚とすぐに交換されます。ゴーストやユンゲラーのように通信交換で進化するポケモンは、その段階で止まり、交換するか、ショップの **つながりのヒモ** をボックスで使うと進化します。イワーク（メタルコート）やシードラ（りゅうのウロコ）のように道具も必要な交換進化は、先にボックスの個体詳細でその道具を持たせる必要があります。カブルモとチョボマキは、お互いを交換するか、相手がフレンドのときにつながりのヒモを使うと進化します。
8. 🗼 **バトルタワーに挑戦。** YPoke をつなげると、Lv50 のポケモン3匹で連勝に挑めます。自分のエントリーか、レンタルの3匹で戦います。20戦目と50戦目でタワーの主に勝つとトロフィーがもらえ、集めた BP は交換所で使えます。同僚とのランキングも見られます。

## ツアー

<table>
<tr>
<td width="45%" align="center"><img src="assets/floating-pet.gif" width="340" alt="デスクトップのフローティングペット — ホバー表示と右クリックメニュー"></td>
<td width="55%" valign="middle">
<h3>🐾 デスクトップに置く</h3>
パートナーをメニューバーからデスクトップへ、48〜384px の好きなサイズで。ホバーで今日の使用量、右クリックでメニュー、ドラッグで移動できます。タマゴをクリックするとお祈りし、孵化したポケモンならなでます。クリックではポップオーバーは開きません。<b>右クリック → 開く</b>（またはメニューバーのアイコン）で開きます。上限アラートは吹き出しでも表示されます。
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-pet-interactions-ja.png" width="300" alt="お祈り・なでる動作・すねる姿・エージェントの入力待ちを個別に描画したペットサンプル"><br><small>実際の UI コンポーネント · サンプル状態</small><br><br><img src="assets/screenshot-floating-friends.png" width="300" alt="フローティングペットの横に並ぶ友だち2匹と、片方に浮かぶハート"><br><br><img src="assets/screenshot-pet-xp-ja.png" width="300" alt="すばやく5回クリックしたあと +250K XP バッジが出たホームのスプライト"><br><small>サンプル状態</small></td>
<td width="55%" valign="middle">
<h3>小さな反応を楽しむパートナー</h3>
フローティングペットの上でポインタを動かしたりクリックしたりしてなでたり、タマゴをクリックしてお祈りしたりできます。小さな反応、すねる姿、ときどき現れるイベントの吹き出しも。友だちはペットのすぐ横に少し重なって並び、友だちをなでるとその上にハートが浮かびます。これらは演出で、お祈りによって孵化確率や成長報酬は変わりません。ホームの大きなスプライトや孵化したデスクトップペットをクリックすると実際に育ち、クリックは毎回数えます。すばやく押すと +XP バッジ1つにまとめて足されます。30回のお祈りごとに一言とともに使用量を更新することがあります。エージェントの作業・入力待ち・完了への反応は<a href="#エージェントの動き">手動設定</a>で使えます。
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>メニューバーの相棒</h3>
動く Gen-V スプライトが今日のトークン合計（compact、例：<code>200.7M</code>）の隣に住んでいます。今日のコスト（<code>$</code>）や公式上限 <code>%</code> を追加しても、すべてオフにしてキャラクターだけにしても。
<b>設定 → メニューバーに表示 → ポケモンの成長率</b>をオンにすると、タマゴの孵化、または次の進化・卒業までの進捗が表示されます。ふしぎなアメを使うとすぐに更新され、代表ポケモンを固定していても育てている相棒の成長率を表示します。
</td>
<td width="45%" align="center"><img src="assets/menubar.gif" width="240" alt="メニューバー"><br><img src="assets/screenshot-menu-growth-ja.png" width="240" alt="ポケモンの成長率を表示するメニューバー"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/shiny-banner.gif" width="340" alt="通常 vs 色違い"></td>
<td width="55%" valign="middle">
<h3>✨ ごくまれな偶然、色違い</h3>
色違いはメニューバー・ホームカード・進化ラインで専用カラーになり、進化しても維持されます。図鑑のマスでも所持している色違いの色と ✨ を表示し、詳細で所持している通常・色違いの姿を切り替えられます。アンノーンのマスは A のままで、文字と色は詳細で選びます。専用通知で孵化の瞬間をお知らせします。
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>埋めたくなる図鑑</h3>
<b>図鑑</b>は手に入れた種を1マスにまとめ、4×4配置で1ページ16マスを表示します。名前・番号での検索、レア度・色違いの絞り込み、並べ替えに対応。マウスホイール・トラックパッド、またはクリック範囲を広げた矢印でページを切り替えます。ホームの進化ラインで収集済みのポケモンを押すとその種のページへ移動し(ホームの大きなスプライトを押すと代わりに育ちます)、戻ると元の図鑑ページを表示します。このページは種についての情報だけで、「ボックスに○匹」ボタンから手持ちの個体へ移れます。
<br><br>
<b>ボックス</b>タブには、育成中・フレンド・卒業したポケモンまで、持っているすべての個体がレベル、色違い・性別のマーク、持たせた道具とともに並びます。検索、地方・ランク・色違い・道具での絞り込み、並べ替えに対応。個体を開くと能力・せいかく・個体値・わざ・進化の進み具合と大きな<b>もちもの</b>スロットが出ます。道具を持たせる・入れ替える・外すのはここだけで、交換中のポケモンはロックされます。対戦タブ・進化カード・ホームは道具を表示するだけで、ここへつながります。
</td>
<td width="45%" align="center"><img src="assets/screenshot-collection-pokedex-ja.png" width="300" alt="図鑑 — 1種が1マス"><br><br><img src="assets/screenshot-collection-box-ja.png" width="300" alt="ボックス — 持っているすべての個体とレベル・道具"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-box-chips-ja.png" width="300" alt="グリッドの上に地方・ランクのチップがあり、エピックを選んだボックス"></td>
<td width="55%" valign="middle">
<h3>ボックスも地方・ランクで絞り込む</h3>
ボックスのグリッドの上に、図鑑のヘッダーと同じ2列のチップがあります。上はカントーからパルデアまでの地方、下はランクです。チップの数字はボックスにいる個体の数です。チップを押すと絞り込み、もう一度押すと解除します。地方とランクは1つずつ選べて、検索や絞り込みパネルと組み合わせられます。地方はいまの姿の種で決まるので、イワークがハガネールになるとジョウトに数えます。
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-dex-next-evolution-ja.png" width="300" alt="なでる条件と育成中のゴンベの進み具合3/30が見えるカビゴンの図鑑ページ"></td>
<td width="55%" valign="middle">
<h3>次の進化が見える図鑑</h3>
種の図鑑ページに、その種へ進化する特別な進化と、その種から進化する特別な進化の両方が表示されます。ゴンベのページには「つぎ: カビゴン · 30回なでる」と出ます。育成中のポケモンの今の姿や、これからなる姿なら、カードに3/30のような進み具合が出ます。持っていない種のページにも同じカードが出ます。ホームで分岐する進化ラインの<b>?</b>を押すと育成中の種のページが開き、分岐ごとの条件が並びます。
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-regional-dex-ja.png" width="300" alt="地方ごとの収集数・完成バッジを描画した実際の UI コンポーネントサンプル"><br><small>実際の UI コンポーネント · サンプル状態</small></td>
<td width="55%" valign="middle">
<h3>地方を完成させてバッジを集める</h3>
図鑑を<b>カントー・ジョウト・ホウエン・シンオウ・イッシュ・カロス・アローラ・ガラル・パルデア</b>で絞り、所有数と色違いの数を確認できます。地方ごとの通常・色違い図鑑、アンノーン28フォルム、全国1025種の完成バッジを集めましょう。バッジは収集の記録で、孵化確率や成長には影響しません。
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-pokemon-forms-ja.png" width="300" alt="ロトムのフォルム選択とフォルムごとの個体"><br><small>サンプルのポケモンで実際の UI をローカル描画した画像です。</small></td>
<td width="55%" valign="middle">
<h3>同じ種の別の姿も集める</h3>
ロトムの家電、シェイミのランド・スカイフォルム、シキジカの季節、アンノーンの文字など、対応する第1〜5世代のフォルムを集められます。図鑑で収集数とフォルムごとの個体を確認し、所持フォルムをメニューバーとフローティングペットの代表に選びましょう。ひがしのうみのカラナクシは同じ姿のトリトドンへ進化し、保存・エクスポートでも姿を維持します。タイプ・能力値・特性・技はデフォルトの姿のデータを表示します。
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-provider-settings-ja.png" width="300" alt="ツールごとの記録をオン・オフにする設定画面"></td>
<td width="55%" valign="middle">
<h3>設定はお好みで</h3>
<b>設定 → 集計するプロバイダー</b>で記録するツールを選択。オフにすると、そのプロバイダーの読み取りを停止し、タブ・合計・ポケモンの成長・公式上限の取得から除外します。メニューバー表示項目、更新間隔（1–15分／手動）、ログイン時起動、使用量とパートナーの通知も設定できます。<b>韓国語／英語／日本語／スペイン語／フランス語／ポルトガル語／ドイツ語／ロシア語</b>の UI に対応し、ポケモンの名前・情報に翻訳がなければ英語を使います。
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🍬 上限を使い切ると、ふしぎなアメ</h3>
5時間または週間の使用量上限を使い切ると <b>ふしぎなアメ</b> がもらえます — 5時間上限で1個、週間上限で5個。新しい <b>バッグ</b> タブから使っていまのポケモンを育てましょう。レート制限にかかった瞬間が、レベルアップの瞬間になります。
</td>
<td width="45%" align="center"><img src="assets/screenshot-bag-ja.png" width="300" alt="バッグの中のふしぎなアメとミント"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-shop-ja.png" width="300" alt="トークンショップ — ミント・ふしぎなアメ・ポケモンのタマゴ・レアのタマゴ・光るお守り・エピックのタマゴ"></td>
<td width="55%" valign="middle">
<h3>🛒 使用量で回るショップ</h3>
これまで使ったトークンがそのまま通貨です。数量と合計価格を確認して消耗品をまとめ買いできます。<b>ふしぎなアメ</b>で育て、<b>ミント</b>でせいかくを選んだものに変え、<b>光るお守り</b>で色違い確率を永続的に上げましょう。タマゴを買うと現在のパートナーを手放してやり直せます — 通常の<b>ポケモンのタマゴ</b>、レア以上確定の<b>レアのタマゴ</b>、エピック以上確定の<b>エピックのタマゴ</b>。等級付きのタマゴにも伝説は含まれます。空のバッグにはショップへのボタンがあります。
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>⚔️ 効果ごとに分かれたバトル用の道具</h3>
ショップとバッグの<b>もちもの</b>タブでは、バトル用の道具をこうげき強化・タイプ強化・耐久と回復・すばやさ・命中・急所・状態異常と反撃・天気・専用の道具の見出しに分けて並べます。ショップでは2段目のチップでグループを1つだけ選んで表示できます。ショップはバトルで効果のあるもちものをすべて売っています。タイプのジュエルやピンチきのみから、メモリ、カセット、パワー系の道具まであります。ジュエルは1回で使い切るので20M、パワー系の道具やくろいてっきゅうのように持たせたポケモンの足を引っぱる道具は5Mです。
</td>
<td width="45%" align="center"><img src="assets/screenshot-held-items-ja.png" width="300" alt="こうげき強化・タイプ強化の見出しの下に並ぶショップとバッグのもちもの"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-shop-search-ja.png" width="300" alt="orb で検索したショップ — いのちのたま・ビビリだまがいつもの見出しの下に並ぶ"></td>
<td width="55%" valign="middle">
<h3>🔎 ショップ全体を検索</h3>
チップの上の検索欄ひとつで、すべての道具・メガストーン・タマゴ・スカウト券・わざマシンを探せます。名前はアプリの8言語のどれでも一致するので「orb」でもいのちのたまが見つかり、効果の説明はいまの言語で探します。結果はどのチップを選んでいてもショップの見出しと順番のまま並び、検索欄を空にすると元の画面に戻ります。
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>⚪ パーティのポケモンごとに選べるボール</h3>
パーティのポケモンとタマゴは、みんなモンスターボールから始まります。ショップの <b>ボール</b> タブで、スーパーボールからマスターボールまでさらに26種類のボールを売っています。買ったボールはバッグに入り、同じボールを何個でも買えます。ポケモンやタマゴにボールを使うとバッグから1個減り、そのボールはずっとそのポケモンのものです。別のボールに替えると新しいボールを1個使い、前のボールは戻りません。モンスターボールに戻しても何も戻りません。ホームのパーティのボールを右クリックするか、パーティのメニュー、バッグの <b>使う</b>、ボックスの個体詳細でボールを選びます。ボールはそのポケモンやタマゴについていき、並べ替え・ボックス・孵化・卒業のあとも変わりません。バトル画面はそのままです。
</td>
<td width="45%" align="center"><img src="assets/screenshot-default-ball-ja.png" width="300" alt="全員がモンスターボールに入っているホームのパーティ"><br><img src="assets/screenshot-ball-skins-ja.png" width="300" alt="マスターボール・クイックボール・ラブラブボール・ダークボールを使うホームのパーティ"><br><img src="assets/screenshot-ball-shop-ja.png" width="300" alt="ショップのボールタブとバッグのボール"><br><img src="assets/screenshot-ball-consumable-ja.png" width="300" alt="所持数が見えるショップのボールカードと、ボールを1個使う選択メニュー"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>💥 攻撃技の効果がすべて動く</h3>
バトルとジムで、すべての攻撃技が本来の効果を発揮します。ひるみ・やけどなどの追加効果、反動・吸収、とびひざげりを外したときのダメージ、ナイトヘッド・いかりのまえばのような固定ダメージ、一撃必殺、重さ・HP・すばやさで変わる威力、ソーラービーム・そらをとぶのような2ターン技、げきりんやしめつける系の技、ふいうち・ねこだまし、イカサマ・ボディプレス、みらいよち、まもるを破るフェイントまで対応します。<b>しぜんのめぐみ</b>と<b>なげつける</b>の2つだけは対象外で、何も起きません。きのみ・道具ごとの威力データをアプリが持っていないためです。威力が効果で決まる技は、わざマシンのショップと技の選択で<b>威力 —</b>と表示され、ショップにはジャイロボール・エレキボール・けたぐり・きしかいせいなど14個のわざマシンが加わりました。とくせいもバトルですべて動きます。281個のとくせいが効果を発揮し、残りはこの1対1のバトル形式では効果がありません。バトルスイッチやダルマモードのようなフォルムチェンジはリプレイにも表示されます。
</td>
<td width="45%" align="center"><img src="assets/screenshot-set-power-tms-ja.png" width="300" alt="わざマシンのショップをボールで検索した結果 — ウェザーボールは威力 50、ジャイロボールとエレキボールは威力 —"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>📊 公式の上限、Antigravity にも</h3>
Antigravity 2.0 と IDE が推定値ではなく実際のクォータを返します。Gemini モデル群と Claude &amp; GPT モデル群がそれぞれ <b>5時間</b>・<b>週間</b> のバケットとリセットのカウントダウンを持ち、Claude Code・Codex と並んで表示されます。バックグラウンドではトークンファイルを読み、OAuth 資格情報を自動更新できます。手動更新では Keychain にアクセスする場合があります。
</td>
<td width="45%" align="center"><img src="assets/screenshot-antigravity-limits-ja.png" width="300" alt="Antigravity の公式上限 — モデル群ごとの5時間・週間バケット"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-scan-folders-ja.png" width="300" alt="設定 → 詳細の追加スキャンフォルダ"></td>
<td width="55%" valign="middle">
<h3>📁 ログが既定の場所にないときは指定できます</h3>
ツールがセッションを既定のパスの外に置く場合は <b>設定 → 詳細</b> で独自のルートを追加してください — カンマ・改行区切り、<code>*</code> ワイルドカード、いま何個のフォルダが一致しているかをその場で表示します。プロバイダーごとにリストが分かれているので、あるツールのフォルダが別のツールのパーサーに渡ることはなく、追加したパスは既定のパスを置き換えるのではなく加算されます。
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🔑 Keychain なしで公式上限</h3>
キャッシュされた上限トークンが切れると、公式の Claude 上限は更新を押すまで止まり、その更新が Keychain のパスワードプロンプトを出すことがありました。代わりに <b>設定 → 詳細</b> に <b>claude.ai セッションキー</b> を貼り付けてください — 上限を claude.ai から直接読むので Keychain には一切触れず、自動ポーリングが最新に保ち、保存した瞬間にキーを検証します。
</td>
<td width="45%" align="center"><img src="assets/screenshot-session-key-ja.png" width="300" alt="設定 → 詳細の claude.ai セッションキー"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-model-breakdown-ja.png" width="300" alt="Pi のモデル別トークン内訳"></td>
<td width="55%" valign="middle">
<h3>🧮 一つのセッションログに複数のモデル</h3>
Pi は複数のモデルを一つのセッションログに流すことがあります。使用量は一律の「pi」ではなく<b>実際のモデル id</b> に帰属するようになり、一日に複数のモデルを使った場合はポップオーバーが本日のトークンをモデルごとに大きい順で表示します。
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-pokemon-profile-ja.png" width="300" alt="すばやい操作・もちもの・技が見えるボックスのポケモンのプロフィール"><br><br><img src="assets/screenshot-status-moves-ja.png" width="300" alt="レベルアップ技と変化技のグループが見える技の選択"><br><br><img src="assets/screenshot-move-order-ja.png" width="300" alt="カードに分かれた4つの技の枠と、埋まった枠の上下の矢印と忘れるボタン"><br><br><img src="assets/screenshot-forget-moves-ja.png" width="300" alt="技を1つ忘れて3つだけになり、4つ目の枠が空いたリザードン"></td>
<td width="55%" valign="middle">
<h3>一匹ごとに固有のプロフィール</h3>
<b>ボックス</b>でポケモンを開くと、レベル・性別・せいかく・とくせい・個体値・計算された能力値・もちもの・技を確認できます。種の説明ととくせい・技は選択言語を優先し、PokéAPIに翻訳がない場合は英語を使用します。
<br><br>
<b>変化技</b>も技の選択で専用のグループから選べます。レベルアップ・わざマシン・タマゴわざで覚えると表示されます。1対1のバトルで効果がある第9世代の変化技はすべて使えます。能力ランクの変化、回復、まもる・みがわり、状態異常、ちょうはつ・アンコール、壁・設置わざ・フィールド、タイプ・特性・もちものを変える技、バトンタッチなどの交代技、ゆびをふるのように技を呼び出す技まで対応します。シングルバトルで何も起きない少数の技は技の選択に出ません。ふきとばし・ほえる、逃げられなくする技（くろいまなざし・とおせんぼう・クモのす・フェアリーロック）、おさきにどうぞ・さきおくり、メロメロ・ゆうわく、ワイドガード・さいはいです。バトルではトレーナーと同じルールで使います。
<br><br>
技の枠は一つずつカードに分かれています。埋まった枠の<b>▲/▼</b>ボタンで上や下の枠と入れ替えられるので、技を選び直さずに順番だけ変えられます。<b>⊖</b>（忘れる）ボタンで枠を空にすると、残した技だけでバトルします。技は1つ以上残ります。
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>📚 パーティ全員が育ちます</h3>
パーティのポケモンは、メインだけでなく全員が、使用量で得た経験値をすべて受け取ります。トークンが増えるのは1回だけです。スロットで待っているタマゴは、温めるまで受け取りません。画像は同じパーティの使用前と使用後のボックスです。
<br><br>
メイン以外のパーティのポケモンは、経験値・レベル・友だち・タイプだけで進める段階ならその場で進化します。道具・通信交換・なでる・バトルが必要な段階は待ち、ボックス画面に次の段階が出ます。<b>がくしゅうそうち</b>の販売は終わりました。持っていた分はショップの価格でウォレットに戻しました。
</td>
<td width="45%" align="center"><img src="assets/screenshot-party-growth-ja.png" width="300" alt="ボックス画面が2枚。同じパーティ6匹の使用前と使用後で、全員のレベルが上がっています"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-stored-friends-ja.png" width="300" alt="預け中のフシギダネを選べる友だち選択と、リザードンの横を歩くフシギダネが見えるホーム"></td>
<td width="55%" valign="middle">
<h3>🤝 ボックスのポケモンも一緒に歩く</h3>
卒業したポケモンだけでなく、ボックスで待っているポケモンもパーティに入れられます。選択画面では<b>預け中</b>の印がつきます。パーティに入ると、いまの姿のままホームとフローティングペットでメインの横を歩きます。もう一度育てるとそのポケモンがメインになり、育てていたポケモンはそのポケモンがいたボールか空いたボールに移ります。ポケモンのタマゴが届いたとき、6つのボールに空きがあれば、いまのポケモンはそこへ移ります。
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🎒 6匹のパーティ</h3>
6匹のパーティと一緒に歩けます。ホームにボールが6つ並び、タップするとメインにする・並べ替える・ボックスへ送るができ、空のボールからはボックスのポケモンを呼べます。タマゴは専用の枠を使います。それぞれショップで買ったボールに入れられます。新しいメインはいつも先頭のボールに入り、ほかのメンバーは自分のボールに残ります。満員で空きがないときだけ、最後のボックスのポケモンがボックスへ戻ります。メインが卒業するとボックスへ行き、新しいタマゴがそのボールに入ります。パーティが満員のときにタマゴが届くと、ボックスへ送る子を選び、いまのポケモンがそのボールに移ります。フローティングペットはパーティ全員を1列で見せ、メインは前に大きく立ちます。設定かペットの右クリックメニューで別の配置を選べます：同じ大きさの1列、2列、メインだけ。パーティのポケモンをドラッグして動かし、1匹ずつ隠したり大きさを変えたりできます。この設定はパーティが変わってもそのポケモンについていきます。
</td>
<td width="45%" align="center"><img src="assets/screenshot-party-ja.png" width="300" alt="6匹のパーティが並ぶホーム。先頭がリザードン、続いてボックスの4匹"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-lineup-actions-ja.png" width="300" alt="イワークのパーティボールに出る対戦エントリーに入れると、パーティ外のカイオーガのエントリー行に出るパーティに入れる"></td>
<td width="55%" valign="middle">
<h3>🔥 パーティと対戦エントリーをすぐ行き来</h3>
パーティは育ち、対戦エントリーは戦います。2つは別々のままです。ホームのパーティボールをタップすると<b>対戦エントリーに入れる</b>か<b>対戦エントリーから外す</b>が出ます。パーティ外のエントリー行には<b>パーティに入れる</b>があり、そのポケモンも育てられます。エントリーのルールはそのままです。最大6匹、同じ種類は1匹、同じ道具は1つ、交換中のポケモンは不可、1匹は必ず残ります。できないときはボタンの下に理由が出ます。
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>➡️ 進化が止まったポケモンは自動で次へ</h3>
経験値は足りているのに、次の進化がなでる・友だち・道具のようにあなたの操作を待つことがあります。そのときホームに、必要なことと次へ進むまでの残り時間が出ます。30分アプリを開かないと、そのポケモンは育った分を持ったままボックスへ移ります。次の進化にいちばん近いボックスのポケモンが代わりに育ち、いなければ新しいタマゴが届きます。<b>待ち続ける</b>を押すと、進化するまでそのポケモンを育て続けます。
<br><br>
ボックスで待っているポケモンが、もう進む段階がなく育ちきると、自動で卒業して図鑑に入り、パーティの枠はそのままです。自動で進む機能は<b>設定 › 一般</b>でオフにできます。
</td>
<td width="45%" align="center"><img src="assets/screenshot-move-on-ja.png" width="300" alt="30回なでる必要があるゴンベと、ボックスへ移るまでの残り時間、待ち続けるボタンが見えるホーム"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>✋ 進化は自分で決める</h3>
<b>設定 › 一般</b>で<b>自動で進化</b>をオフにすると、進化できるポケモンはホームとボックス詳細に<b>進化</b>ボタンを出して待ち、経験値はたまり続けます。進化の石・交換・ふしぎなアメ・メガシンカはそのまますぐ進化します。
</td>
<td width="45%" align="center"><img src="assets/screenshot-ready-to-evolve-ja.png" width="300" alt="進化ボタンと進化せずに卒業ボタンが見える、進化できるヒトカゲのホームとボックスのカード"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-miracle-trade-ja.png" width="300" alt="ミラクル交換に出しているイーブイのボックス詳細と取り下げるボタン"></td>
<td width="55%" valign="middle">
<h3>✨ ミラクル交換</h3>
交換できるポケモンのボックス詳細で <b>ミラクル交換に出す</b> を押すと、YPokeの対戦チャンネルにカードとして出ます。カードの <b>교환하기</b>（交換する）を押して最初に自分のポケモンを選んだ同僚と、すぐに交換されます。カードには誰が何を受け取ったかが表示され、二人ともDMを受け取り、両方のポケモンは通常の交換と同じように届きます。出せるのは一度に一匹です。出したポケモンはほかの交換に使えず、ボックス詳細かカードの取り下げボタンで取り下げられます。24時間たつと自動で取り下げられます。ボットに対戦チャンネルが設定されているときだけボタンが表示されます。
<br><br>
Slackのポケモン選択リストは、見た目が同じポケモンを性別・色違い・性格、その次に #2/#3 で見分けられるようになりました。
<br><br>
会社の外でも、Slackコマンド <code>/파티</code>・<code>/박스</code>・<code>/가방</code> でバトルのパーティ、ボックス、バッグとトークン残高を自分だけに表示できます。アプリが会社で最後に同期した内容です。<code>/파티</code> ではバトルのエントリー・わざ・持ち物も変えられ(わざと持ち物のメニューは、入力に合わせて覚えられる全てのわざと持たせられる全ての道具を探せます。<code>/트레이닝</code> も同じです)、<code>/박스</code> からエントリーに入れられます。変えたエントリーは同僚の <code>/대결</code> ですぐ使われ、アプリは次に会社で同期したときに受け取ります。<code>/상점</code> では、最後に同期した残高からSlackで買った分を引いたトークンでアプリのショップの品を買えます。買った品はSlackのエントリーですぐ使え、アプリは次に会社で同期したときに購入を確定します。<code>/트레이닝</code> では、パーティやボックスのポケモンにミント・とくせいカプセル・とくせいパッチ・おうかん・ものまねハーブを使い、アプリで進化できるポケモンはつながりのヒモで進化させ、フォルムやわざを変えられます。バッグの道具か同じ残高で払います。変えたポケモンは同僚の <code>/대결</code> ですぐ使われ、アプリは次に会社で同期したときに受け取ります。<code>/교환</code> ではボックスのポケモンで同僚に交換を申し込み、進行中の交換を確認できます。<code>/미라클</code> ではボックスのポケモンをミラクル交換に出したり取り下げたりできます。受け取ったポケモンはアプリが次に会社で同期したときに届きます。Slackでエントリーに入れたりトレーニングしたりしたポケモンは、アプリが同期したあとに交換できます。
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🧪 トレーナーのチームのように、とくせい・せいかく・個体値・フォルムを整える</h3>
ジムトレーナーのチームが持てるものは、あなたのチームも持てます。<b>ミント</b>はもうせいかくを引き直しません。ホームやボックスのページでせいかくの横の<b>かえる</b>を押すと、5×5のせいかく表が開きます。行は上がる能力、列は下がる能力で、補正なしのせいかくは対角線に並びます。せいかくを選んで確定します。バッグにミントがなければ、確定のときに1つ買ってそのまま使います。
<br><br>
ショップの育成タブに<b>とくせいカプセル</b>（もう一つの通常とくせいへ）、<b>とくせいパッチ</b>（通常 ↔ 隠れとくせい）、<b>ぎんのおうかん</b>（個体値1つを31に）、<b>きんのおうかん</b>（6つすべて）が加わりました。フォルムを変える大切なものは使ってもなくなりません：<b>うつしかがみ</b>（けしんフォルム ↔ れいじゅうフォルム）、<b>いでんしのくさび</b>（キュレム）、<b>キズナのタヅナ</b>（バドレックス）、そして下の<b>グラシデアのはな</b>・<b>ロトムのカタログ</b>・<b>いんせき</b>。フォルムのタイプ・とくせい・能力はそのままバトルに出ます。
</td>
<td width="45%" align="center"><img src="assets/screenshot-nature-picker-ja.png" width="300" alt="5×5のせいかく表を開いたボックスページと、とくせいカプセル・とくせいパッチ・きんのおうかん、個体値ごとのぎんのおうかん"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🌸 シェイミ・ロトム・デオキシス・ケルディオのフォルム用アイテム</h3>
<b>グラシデアのはな</b>はシェイミを昼はスカイフォルムに、いつでもランドフォルムにします。<b>ロトムのカタログ</b>があると、ボックスページのフォルムメニューからロトムの家電フォルム5種のどれかを選べ、<b>いんせき</b>はデオキシスのフォルムを選べます。ロトムの家電のわざはフォルムに合わせて出入りします。<b>ケルディオ</b>はアイテムなしで、バトルのわざに<b>しんぴのつるぎ</b>があるとかくごのすがたになります。
</td>
<td width="45%" align="center"><img src="assets/screenshot-form-items-ja.png" width="300" alt="ロトムのカタログの横のフォルムメニューをウォッシュロトムにしたロトムのボックスページ"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🧿 フォルムを変えるもちもの</h3>
<b>げんしのたま</b>、<b>オリジン</b>系アイテム、<b>さびたつるぎ・たて</b>、<b>ウルトラネクロZ</b>、<b>プレート</b>、<b>カセット</b>、<b>メモリ</b>を持つポケモンは、ホーム・ボックス・バトルでそのフォルムの姿・タイプ・能力で表示されます。メガジガルデは専用の姿で描かれます。
</td>
<td width="45%" align="center"><img src="assets/screenshot-held-item-forms-ja.png" width="300" alt="あいいろのたまを持つカイオーガのボックスページ。ゲンシカイオーガの姿と能力で描かれる"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🎀 見た目だけ違うフォルムもタマゴから孵ります</h3>
ビビヨン、マホイップ、トリミアン、フラベベ系、イキリンコ、シャリタツ、メテノ、バケッチャ・パンプジン、ガチモノのヤバチャ・ポットデスなどが自分のフォルムで孵り、図鑑の枠とイロチの姿も別に持ちます。動く姿がないポケモンは静止画で表示されます。もちもので変わるフォルムは、バッグ、タワー、仲間の行でも表示されます。
</td>
<td width="45%" align="center"><img src="assets/screenshot-cosmetic-forms-ja.png" width="300" alt="スーパーサイズのパンプジンのボックスページ。専用の姿で描かれる"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🌺 オドリドリ・ネクロズマ・ジガルデのフォルムを変えられます</h3>
4種の<b>みつ</b>でオドリドリのスタイルが変わります。<b>N-ソーラライザー</b>と<b>N-ルナライザー</b>は、持っているソルガレオ・ルナアーラとネクロズマを合体させます。<b>ジガルデキューブ</b>はジガルデを10%フォルム・50%フォルム・スワームチェンジに切り替えます。ジガルデナイトとウルトラネクロZは、使えるフォルムでも働きます。合体したキュレム・バドレックス・ネクロズマのフォルムはタマゴから孵らなくなりました。
</td>
<td width="45%" align="center"><img src="assets/screenshot-nectar-forms-ja.png" width="300" alt="センスのスタイルが選ばれたオドリドリのボックスページ"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🏝️ リージョンフォームがタマゴから孵ります</h3>
アローラ・ガラル・ヒスイ・パルデアのリージョンフォームが、その系統のタマゴから孵るようになりました。その系統のタマゴ4個に約1個の割合で、まだ集めていないフォームは2倍出やすくなります。リージョンフォームは自分のタイプ・能力値・特性・わざで戦います。ニャイキングやサニゴーンのようにリージョンフォームからしか進化しないポケモンはリージョンフォームからのみ育ち、ペルシアンなどは通常の姿からのみ育ちます。すでに進化したポケモンはそのままです。
</td>
<td width="45%" align="center"><img src="assets/screenshot-regional-forms-ja.png" width="300" alt="アローラのライチュウのボックスページ。でんき・エスパータイプと専用の能力値が表示される"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🌱 ものまねハーブでタマゴわざ</h3>
技の選択で、わざマシンの次にそのポケモンの攻撃の<b>タマゴわざ</b>が並びます。そのポケモンに<b>ものまねハーブ</b>を使うまではロックされています。ハーブ1つでずっとおぼえられ、進化前の姿のタマゴわざも入ります。技の選択で<b>ものまねハーブを使う</b>を押すか、バッグから使います。バッグになければ、確定のときに1つ買ってそのまま使います。
</td>
<td width="45%" align="center"><img src="assets/screenshot-egg-moves-ja.png" width="300" alt="ロックされたタマゴわざ2つと、ものまねハーブが必要・ものまねハーブを使うボタンが見えるリザードンの技の選択"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-battle-ja.png" width="300" alt="バトルタブのエントリー — 出る順に並んだ最大6匹"><br><br><img src="assets/screenshot-battle-held-item-ja.png" width="300" alt="道具を持つポケモンだけを表示するエントリー選択画面のカバンフィルター"><br><br><img src="assets/screenshot-gyms-ja.png" width="300" alt="ジムリーダー・アジト・四天王とバッジケース"></td>
<td width="55%" valign="middle">
<h3>⚔️ ジム、四天王、バッジケース</h3>
<a href="bot/README.md">YPoke</a> の連携を済ませると、<b>バトル</b>タブは3つのサブタブに分かれます。<b>エントリー</b>にはバトルに出るポケモンを最大6匹まで順番に並べ、<b>バトル</b>にはジム、<b>履歴</b>には最近のバトルがあります。ひんしになると次のポケモンが出て、途中で交代はできません。同じポケモンは1匹だけ並べられ(フォルムやメガシンカも同じポケモンとして数えます)、同じ道具を持てるのも1匹だけです。ボットもすべてのバトルにこの2つのルールを適用します。<b>自動</b>ならいま育てているポケモンが出ます。各行にはバトルのレベルで実際に戦う能力値が出て、性格で上がる能力値に↑、下がる能力値に↓が付きます。能力値とタイプはその個体のフォルムに従います。
<br><br>
エントリー枠を開くと出る選択画面で、カバンボタンを押すと道具を持つポケモンだけに絞れます。
<br><br>
Slack で同僚とバトルすると(<code>/대결</code>)、結果カードはチャンネルに、ターンのログはそのカードのスレッドに投稿されます。対戦するポケモンが替わるたびに、ログには両方のポケモンの大きな絵が出て、挑戦した側が左です。
<br><br>
<b>ジム</b>には地方ごとにタイプとチームの違う8人のリーダーが2列で並びます。チームはLv50以下で戦い、Slack には何も投稿されません。勝つとバッジがもらえ、わざマシンがもらえることもあります。ジムの下の<b>アジト</b>は続けて戦う連戦です。毎回チームは全回復し、負けると最初からやり直しです。その下の<b>四天王</b>の連戦は、バッジを8個集めると開きます。<b>バッジケース</b>で地方ごとのバッジを確認できます。
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>▶️ バトルを見返す</h3>
ジムのバトルはターンごとに再生されます。技・ダメージ・HP バー・双方の残りのポケモンを確認でき、早送り・次のターン・スキップで結果まで進められます。技名はアプリの言語で表示されます。メガシンカやフォルムチェンジしたポケモンは、リプレイと結果のチーム欄でその姿で表示されます。リプレイが終わると、スキップの位置に次の操作(例: 最初からやり直す)のボタンが出ます。
</td>
<td width="45%" align="center"><img src="assets/screenshot-gym-replay-ja.png" width="300" alt="バトルの途中で止めたジムのリプレイ"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-tower-ja.png" width="300" alt="バトルタブのタワー — 23連勝、エントリーの3匹、37 BP と挑戦ボタン"></td>
<td width="55%" valign="middle">
<h3>🗼 バトルタワー</h3>
バトルタブの<b>タワー</b>は、Lv50 の3対3で連勝を目指すモードです。<b>マイエントリー</b>か<b>レンタル</b>を選びます。自分の3匹で戦うか、わざが決まったレンタルポケモン3匹を借ります。バトルは10戦で1セットです。勝つと次のバトルへ進み、負けると挑戦は終わります。最高記録は残ります。<b>20戦目</b>と<b>50戦目</b>ではタワーの主が待っていて、勝つとトロフィーがもらえます。レンタルでは勝つたびに、倒した相手のポケモンを1匹チームに入れ替えられます。
<br><br>
勝つと <b>BP</b> がもらえます。BP はタワーの交換所で使えて、<b>伝説スカウトチケット</b>もここで買えます。同僚タブでは、つながった同僚のタワーランキングを見られます。Slack の <code>/타워</code> は最高連勝ランキングをチャンネルに投稿し、同僚を付けるとその人の記録を投稿します。初めてタワーの主に勝ったときと最高記録を出したときも、バトルチャンネルに投稿されます。挑戦ボタンの下のチェックボックスで止められます。
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>⏩ タワーを自動で進める</h3>
どちらのモードでも、挑戦ボタンの上の<b>自動で進む</b>をオンにすると挑戦が続きます。勝つたびに結果画面でリプレイが流れ、終わると次のバトルが始まります。レンタルではチームをそのまま使います。負けたとき、リクエストが失敗したとき、<b>止める</b>を押したときに終わり、最後の結果が画面に残ります。ポップオーバーを閉じても進み、チェックボックスはモードごとに覚えています。
</td>
<td width="45%" align="center"><img src="assets/screenshot-tower-auto-ja.png" width="300" alt="タワーの結果カード — 自動で進行中 · 24連勝の行と止めるボタン"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-named-ja.png" width="300" alt="バトルタブのネームド — 連携した同僚と挑戦ボタン、1人の横にトロフィー"></td>
<td width="55%" valign="middle">
<h3>🎯 ネームドゴースト</h3>
バトルタブのサブタブの<b>ネームド</b>で連携した同僚を選ぶと、その同僚が最後にアップロードした対戦エントリーと Lv50 で対戦します。相手には通知されず、記録も残りません。結果とリプレイはジム戦と同じです。その同僚に初めて勝つとトロフィーがもらえ、同僚タブの名前の横に表示されます。
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-champion-finale-ja.png" width="300" alt="チャンピオンが隠したパートナーを示す四天王の連戦と、そのパートナーが出てくるリプレイ"></td>
<td width="55%" valign="middle">
<h3>👑 チャンピオンが隠したパートナー</h3>
ジムリーダーは自分の地方の自分のタイプのポケモンを3〜6匹出します。どのポケモンも強い技4つと道具を持っています。チャンピオンはその地方の伝説のポケモンを連れ、もう1匹のパートナーを隠しています。連戦には <b>+1 ?</b> とだけ表示され、先の6匹がすべてひんしになってから、回復なしで出てきます。
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>✨ 隠れた強者</h3>
チャンピオンに勝つと、各地方の四天王の下に<b>隠れた強者</b>が現れます。6匹と正体を隠した最後の1匹を相手に、1回だけ戦います。初めて勝つと、威力100以上のわざマシン、その地方の伝説のポケモンの色違いのタマゴ、ふしぎなアメ16個、その地方の専用道具がもらえ、バッジケースに紋章が加わります。ショップでは NPC トレーナーが持つ道具をすべて売っています。べにいろのたま・あいいろのたま、プレート、半減きのみ、パンチグローブなどです。
</td>
<td width="45%" align="center"><img src="assets/screenshot-hidden-boss-ja.png" width="300" alt="隠れた強者に勝って受け取った初回クリアの報酬"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-growth-mode-ja.png" width="300" alt="アクティブ時間に合わせた成長の基準"></td>
<td width="55%" valign="middle">
<h3>トークンでも、時間でも育てる</h3>
コーディングエージェントが使ったトークンで育てるか、キーボードの前にいた時間で育てるかを選べます。時間モードでは、アクティブな1秒ごとに成長 <b>25K</b> とショップのトークン <b>25K</b> がたまります。5分を超える無操作、スリープ、画面ロックの間はたまりません。選択は下書きで、<b>保存</b>を押すと適用。卒業済みの進化系統から再び孵化すると<b>2倍の速さ</b>で育ちます。ホームの孵化・成長バーにポインタを重ねると使用量・目標と進捗率を表示します。
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-activity-views-ja.png" width="300" alt="期間を選べる棒グラフと16週間の活動グリッド"></td>
<td width="55%" valign="middle">
<h3>活動を好きな表示で</h3>
棒グラフの見出しから<b>7日・14日・21日・今月</b>を選択。複数のツールを使うとツール別に積み上がり、ホバーで日別合計と内訳を確認できます。<b>グラフをクリック</b>すると<b>16週間の活動グリッド</b>に切り替わり、棒グラフの選択期間とは別の範囲を表示します。静かな日もローカルに保存した履歴とラベル付きの振り返りボタンが残り、2日以上の連続使用は炎のバッジに表示されます。
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-quota-alignment-ja.png" width="300" alt="一目でわかる上限"></td>
<td width="55%" valign="middle">
<h3>一目でわかる上限</h3>
リセットのカウントダウンに実際の時刻を添え、すべての上限行の色付きパーセントを右端に揃えます。設定で使用量・残量を選ぶと、数値とグラフの両方が同じ基準に切り替わります。
</td>
</tr>
</table>

## そのほかにも

- **メニューバーのショートカット** — 右クリック・Control クリックで今日の概要、更新、図鑑、設定、フローティングペットの表示切替、終了メニューを開きます。
- **低電力モード** — メニューバーのアニメーションはバッテリー優先の品質で継続します。
- **再接続時の更新** — ネットワークが復帰すると使用量と上限を更新します。
- **代表ポケモン** — 図鑑で所有している種を選び、育成中のポケモンとは別にメニューバーと任意のフローティングペットへ固定。固定中はメニューバーがタマゴ・孵化・進化を追わなくなりますが、育成の進行は Home で引き続き確認できます。
- **アニメーション品質** — メニューバーのスプライトとフローティングペットの滑らかさを選べます（2.5 fps／5 fps／10 fps／オリジナル）。常に表示される2つの表面が同じ設定を共有します。既定の 2.5 fps はこの設定が入る前と同じフレームレートで、5 fps・10 fps はバッテリーを多く使います（実測アイドル CPU 約1.8%／約5.1%）。「オリジナル」はフローティングペットのスプライトを本来のフレーム間隔（通常 20～30 fps、ポップオーバーと同じ）で再生し、バッテリーを多く使います。メニューバーは最大 10 fps のままで、macOS の低電力モードではフレームレートが引き続き制限されます。
- **インタラクティブなフローティングペット** — ホバーで今日の使用量、ポインタやクリックでなでる動作、タマゴのクリックでお祈り、右クリックでメニュー（開くを含む）を開きます。通知や小さなイベントは吹き出しで表示。
- **サービス別タブ** — Claude Code・Codex・Gemini CLI・Antigravity・OpenCode・Hermes Agent・Cursor・Grok CLI・Copilot CLI・Kiro CLI・Pi Agent・omp・omo・Aside・Kimi Code・Devin CLI のうち2つ以上が検出されると、小さなタブでサービス別の詳細を切替（今日の合計は合算のまま）。
- **公式の上限** — Claude・Codex・Antigravity の上限とリセットのカウントダウン、OpenCode Go の5時間・週間・月間利用枠、Grok CLI の週間サブスクリプションクレジットを表示します。利用可能な上限は各ツールのログイン・契約により異なります。
- **連続使用日数** — 2日以上続けて使うと、振り返りボタンの横に炎と日数が表示されます。今日の最初の使用で記録を延ばすまでは灰色です。
- **スプライトの復旧** — アニメーションのダウンロードが失敗すると、代替画像を表示したまま自動で再試行します。
- **追加スキャンフォルダ** — 既定のパスの外にあるログのために、プロバイダーごとにスキャンルートを追加（設定 → 詳細）。
- **複数の Claude アカウント** — 設定フォルダ（`CLAUDE_CONFIG_DIR`）ごとにログインした Claude Code アカウントには公式上限の下にそれぞれのタブが付き、ゲージ・ふしぎなアメ・通知・今日/今月のトークンを個別に表示します。`~/.claude-*` フォルダとエクスポートされた `CLAUDE_CONFIG_DIR` は自動で見つけ、それ以外の場所は設定 → 詳細で追加します。`CLAUDE_SECURESTORAGE_CONFIG_DIR` で固定した、`.credentials.json` だけがあるフォルダも見つけます。リクエスト制限にかかったアカウントはタブが残り、いつ更新を再開するかを1行で表示します。メニューバーの上限 %・コンパニオンの様子・予測は最後に使ったアカウントに従います（設定 → 一般 → 追跡する Claude アカウント）。アカウントごとに claude.ai セッションキーを設定でき（設定 → 詳細）、Keychain なしでもそのアカウントの上限が更新され続けます。
- **消費予測** — 現在の5時間ウィンドウが100%に達する時刻を予測。
- **アプリ内アップデート** — フォークの新リリースをチェックサム確認のうえ自動インストール(自動アップデートをオフにするとワンクリック)、設定に現在のバージョンを表示。
- **使用量のふりかえり** — 週・月・年ごとの図鑑風まとめ（合計・ゲージ・前の期間との比較・最高の日・最長連続・卒業）。ゲージにポインタを重ねると日付と省略しないトークン数を表示し、今週／今月／今年ボタンで現在の期間に戻れます。記録は今年と昨年分をローカルに保存します。

- **ローカルセーブのバックアップ** — 自動スナップショットと破損時の復旧に対応し、設定から以前の保存状態を復元できます。バックアップ履歴は折りたたんだ状態で開き、展開して確認できます。**スナップショットを作成**は一覧の外からすぐに使えます。
- **ポケモンのフォルム** — 第1〜5世代の別フォルムを集め、フォルムごとの個体を確認し、所持フォルムをメニューバーとフローティングペットの代表に選べます。姿は進化・保存・エクスポートでも維持され、以前のアンノーンの文字データも読み込めます。[フォルム一覧](docs/reference/pokemon-forms.md)をご覧ください。
- **ふしぎなアメの一括使用** — 複数のアメをまとめて使い、使用前に成長結果を確認できます。
- **上限の使用ペース** — ゲージの経過時間マーカーと6段階の色で使用ペースを確認できます。メニューバーの上限割合にも同じ色を使用します。

<img src="assets/screenshot-usage-recap-ja.png" width="360" alt="選択した期間の使用量の振り返り">

<small>上のホーム・設定・フォルム・ショップ・バッグ・図鑑・次の進化・ボックス・プロフィール・バトル・タワー・ネームド・ジム・リプレイ・チャンピオン・フローティングの友だち・ボックスの友だち・成長の基準・活動・地方図鑑・ペット操作・振り返り画像は、サンプルデータで実際の UI をローカル描画したものです。ジムの画像は YPoke ボットのカントーのジム一覧を使っています。地方図鑑・ペットのボードは、個別に描画した実際の UI コンポーネントを組み合わせています。 GIF は説明用デモで、以前の配置を示す場合があります。</small>

## エージェントの動き

フローティングペットが AI コーディングエージェントの状態に合わせて動きます。作業中は弾み、入力が必要なときは吹き出しで呼び、作業が終わるとマウスカーソルのそばへ駆け寄ります。エージェントは URL で状態を伝えます:

設定は任意で、手動です。PokeTokenBar がエージェントのフックをインストールしたり、エージェントの設定ファイルを編集したりすることはありません。フローティングペットと**エージェントの動きに反応**をオンにして、次のフックを追加してください。

```text
poketokenbar://agent?state=<working|waiting|done|idle>[&label=<name>][&message=<text>]
```

- `label` と `message` は任意です。URL エンコードして渡すと、プレーンテキストで表示されます。`label`（最大 24 文字）はエージェントの名前で、複数のエージェントが同時に動いてもそれぞれの状態を別々に持ちます。label がなければ、すべてのイベントを 1 つのエージェントとして扱います。
- `working` は 10 分間新しい通知がなければ通常の状態に戻ります。`done` は約 6 秒表示されたあとペットが元の位置へ戻り、`waiting` はそのエージェントの次のイベントかペットのクリックまで残ります。
- エージェントが複数あるときは質問が優先です。吹き出しには最後に待ち始めたエージェントと、ほかに待っている数が表示され、どれか 1 つでも作業中ならペットは弾み続けます。`done` は数秒間 label を表示したあと、前の吹き出しに戻ります。ペットをクリックするとすべての質問が消え、タマゴの表示中ならお祈りし、孵化したポケモンならなでます。クリックではポップオーバーは開かないので、右クリック → 開く かメニューバーのアイコンを使ってください。label は最大 8 個まで追跡します。
- 上限アラートの吹き出しが優先されます。視差効果を減らす・低電力モードでは動かずに吹き出しだけを表示します。
- フローティングペットがオフのときは何も起きません。反応をオフにするには **設定 → フローティングペット → エージェントの動きに反応**。

**Claude Code** — 次の内容を `~/.claude/poketokenbar.sh` に保存します。セッションごとにプロジェクトフォルダ名を label として付けるため、同じフォルダの 2 つのセッションは 1 つの label を共有します。`pgrep` はアプリを終了したあとにフックがアプリを再起動しないようにし、`open -g` はターミナルのフォーカスを奪いません。

```sh
#!/bin/sh
# PokeTokenBar agent hook: sh ~/.claude/poketokenbar.sh <working|waiting|done>
# Labels the agent with the project folder name, percent-encoded (perl ships with macOS).
pgrep -xq PokeTokenBar || exit 0
label=$(printf %s "${CLAUDE_PROJECT_DIR##*/}" | perl -pe 's/([^A-Za-z0-9._~-])/sprintf("%%%02X", ord $1)/ge')
open -g "poketokenbar://agent?state=$1&label=$label" >/dev/null 2>&1
exit 0
```

次に `~/.claude/settings.json` にフックを追加します。`Notification` の matcher は Claude Code のアイドル通知を除外します。これがないと、ターンが終わるたびに「waiting」の吹き出しが残ります。ターンを中断すると（Esc）`Stop` は発火しないため、10 分のタイムアウトか `idle` を送るまでペットは作業中のままです。

```json
{
  "hooks": {
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "sh ~/.claude/poketokenbar.sh working || true" }] }],
    "PostToolUse": [{ "matcher": "*", "hooks": [{ "type": "command", "command": "sh ~/.claude/poketokenbar.sh working || true" }] }],
    "PreToolUse": [{ "matcher": "AskUserQuestion", "hooks": [{ "type": "command", "command": "sh ~/.claude/poketokenbar.sh waiting || true" }] }],
    "Notification": [{ "matcher": "permission_prompt|elicitation_dialog", "hooks": [{ "type": "command", "command": "sh ~/.claude/poketokenbar.sh waiting || true" }] }],
    "Stop": [{ "hooks": [{ "type": "command", "command": "sh ~/.claude/poketokenbar.sh done || true" }] }]
  }
}
```

**ほかのエージェント** — フックやスクリプトから URL を開きます。例: `pgrep -xq PokeTokenBar && open -g 'poketokenbar://agent?state=done&label=my-app&message=Build%20passed' >/dev/null 2>&1 || true`

## 対応ツール

| ツール | 集計範囲 | 公式の上限 |
|---|---|---|
| **Claude Code** | 今日 · 5時間ブロック · 週 · 月 | ✅ 5時間／週間 |
| **Codex** | 今日 · 週 · 月 | ✅ 5時間／週間 |
| **Gemini CLI** | 今日 · 週 · 月 | — |
| **Antigravity** | 今日 · 5時間ブロック · 週 · 月 | ✅ 5時間／週間 |
| **OpenCode** | 今日 · 5時間ブロック · 週 · 月 | ✅ 5時間／週間／月間（OpenCode Go） |
| **Hermes Agent** | 今日 · 5時間ブロック · 週 · 月 | — |
| **Cursor** | 今日 · 5時間ブロック · 週 · 月 | — |
| **Grok Build CLI** | 今日 · 5時間ブロック · 週 · 月 | ✅ クレジット上限（週間） |
| **Copilot CLI** | 今日 · 5時間ブロック · 週 · 月 | — |
| **Kiro CLI** | 今日 · 5時間ブロック · 週 · 月 | — (推定値) |
| **Pi Agent** | 今日 · 5時間ブロック · 週 · 月 | — |
| **omp** (oh-my-pi) | 今日 · 5時間ブロック · 週 · 月 | — |
| **omo** (senpi) | 今日 · 5時間ブロック · 週 · 月 | — |
| **Aside** | 今日 · 5時間ブロック · 週 · 月 | — |
| **Kimi Code** | 今日 · 5時間ブロック · 週 · 月 | — |
| **Devin CLI** | 今日 · 5時間ブロック · 週 · 月 | — |

Grok のトークン使用量は Grok Build CLI のローカルセッションログ、週間サブスクリプションクレジットは CLI に保存されたログインから取得します。期限が切れたら Grok CLI を一度起動して更新してください。OpenCode Go の上限には OpenCode が保存した Go API キーを使います。Grok Bot のクラウド使用量と、そのクラウド契約の上限は連携していません。

すべてローカルから読み取り — 外部の使用量CLIは不要。ツールはプロバイダーの実装と登録で追加します（[CONTRIBUTING.ja.md](CONTRIBUTING.ja.md) 参照）。

## インストール

### 必要条件

macOS 14+（Apple Silicon または Intel）。それだけ — トークン使用量はローカルの Claude Code・Codex・Gemini CLI・Antigravity・OpenCode・Hermes Agent・Cursor・Grok CLI・Copilot CLI・Kiro CLI・Pi Agent・omp・omo・Aside・Kimi Code・Devin CLI データから直接読み取り、外部の使用量 CLI は不要です。

### インストール・アップデート

このフォークのリリースビルドは **Apple Silicon 専用**です。PokeTokenBar が起動中なら先に終了してから:

```bash
curl -L https://github.com/w8385/PokeTokenBar-yp/releases/latest/download/PokeTokenBar-yp-arm64.zip -o /tmp/PokeTokenBar-yp.zip \
  && ditto -x -k /tmp/PokeTokenBar-yp.zip /Applications \
  && xattr -dr com.apple.quarantine /Applications/PokeTokenBar.app \
  && open /Applications/PokeTokenBar.app
```

アップデートしても進行は引き継がれます。セーブデータは `~/Library/Application Support/PokeTokenBar` に残ります。
v2.5.7-yp7 からはアプリが自分でアップデートします。新しいリリースはポップオーバーが閉じている間にインストールし、開き直します。設定 → アップデート → 自動アップデートでオフにできます。

フォークには Homebrew Cask がありません。`chattymin/tap/poke-token-bar` はフォークの機能がない本家アプリをインストールします。

### ブラウザでダウンロードした場合

展開して `PokeTokenBar.app` を `/Applications` に移動します。ad-hoc 署名（公証なし）のため、初回起動時に Gatekeeper が「開発元が未確認」の警告を表示します。次のいずれかで一度だけ解除してください。

- **Finder:** `PokeTokenBar.app` を右クリック（または Control+クリック）→ **開く** → ダイアログで再度 **開く**。
- **ターミナル:** `xattr -dr com.apple.quarantine /Applications/PokeTokenBar.app`

### ソースからビルド

```bash
swift build                  # デバッグ
swift test                   # ユニットテスト
./scripts/build-app.sh       # release → PokeTokenBar.app → /Applications
```

## データソース

| ソース | 用途 | 備考 |
|---|---|---|
| `~/.claude/projects/**/*.jsonl`、`<設定フォルダ>/projects/**/*.jsonl` | Claude Code daily/blocks/weekly/monthly | 直接読み取り；メッセージ id で重複排除；増分キャッシュ |
| `~/.claude.json`、`~/.claude-*/.claude.json` | Claude アカウント：ログイン中の設定フォルダとアカウント名 | `oauthAccount` ブロックのみ使用；エクスポートされた `CLAUDE_CONFIG_DIR` と設定 → 詳細のフォルダも対象 |
| `~/.claude/history.jsonl`、`<設定フォルダ>/history.jsonl` | アカウントごとの Claude トークン；最後に使ったアカウント | セッション id とプロンプト時刻のみ読み取り、プロンプト本文は読みません；追加された行だけを読み取り |
| `~/.gemini/tmp/**/chats/*.json(l)` | Gemini CLI daily/monthly | セッションレコード（メッセージ別 `tokens`）；週間 = daily 合算 |
| `~/.gemini/antigravity/conversations/*.db`<br>`~/.gemini/antigravity-cli/conversations/*.db`<br>`~/.gemini/antigravity-ide/conversations/*.db` | Antigravity daily/blocks/weekly/monthly | SQLite 読み取り専用；Cascade protobuf blob の呼び出し単位の使用量；Antigravity 2.0/Core, CLI, IDE をサポート；Gemini には合算しない独立プロバイダ；サブスクのためコストは推定しない |
| `~/.codex/sessions/**/*.jsonl` | Codex daily/monthly | `token_count` イベント；週間 = daily 合算 |
| `~/.local/share/opencode/opencode.db` | OpenCode daily/blocks/weekly/monthly | SQLite 読み取り専用；レガシー `storage/message` JSON にも対応 |
| `~/.hermes/state.db` | Hermes Agent daily/blocks/weekly/monthly | SQLite 読み取り専用；セッショントークン合計と保存済みコスト |
| `~/Library/Application Support/Cursor/User/globalStorage/state.vscdb` | Cursor daily/blocks/weekly/monthly | SQLite 読み取り専用のフォールバック（`cursorDiskKV` バブルエントリの `tokenCount`）；サインイン時は `cursor.com` ダッシュボード API が主ソース（プライバシー参照） |
| `cursor.com`（ダッシュボード API） | Cursor daily/blocks/weekly/monthly | 非公式 JSON endpoint（`get-filtered-usage-events`）；セッションは `state.vscdb` の `cursorAuth/accessToken` または `CURSOR_SESSION_TOKEN`；プロバイダー更新のたびに再取得；ネットワーク失敗時はアカウント単位に分離された最大6時間以内のディスクキャッシュで代替；`CURSOR_USAGE_API=0` で無効化 |
| `opencode.ai`（OpenCode Go 使用量 API） | OpenCode Go 公式の5時間／週間／月間の使用率 | opencode.ai コンソールが使う非公式 JSON エンドポイント（`/zen/go/v1/usage`）；`opencode.db` の `credential` テーブルにある OpenCode Go API キー（なければ `auth.json`）を Bearer で使用；Go キーがある場合のみ呼び出し、失敗時は上限のみ非表示 |
| `cli-chat-proxy.grok.com`（Grok 課金 API） | Grok 公式のクレジット上限（現在の期間） | Grok CLI の `/usage` 画面が使う非公式 JSON エンドポイント（`/v1/billing?format=credits`）；`$GROK_HOME/auth.json`（既定 `~/.grok`）のアクセストークンを Bearer で使用；トークンを自分では更新しないため、ログイン期限切れ時は Grok を一度実行するよう案内；失敗時は上限のみ非表示 |
| `api2.cursor.sh`（ダッシュボード上限 API） | Cursor 公式の月間 included usage | Connect RPC `GetCurrentPeriodUsage`；`state.vscdb` または `CURSOR_SESSION_TOKEN` の Bearer JWT；usage events と同じ無効化スイッチ |
| `~/.grok/sessions/**/updates.jsonl` | Grok Build CLI daily/blocks/weekly/monthly | `turn_completed` レコード（ターン単位の `usage`、サーバー報告のコスト）；`$GROK_HOME` を設定していればそのパス；サブエージェントのセッションは親ターンに合算済みのため除外 |
| `~/.copilot/session-store.db` | Copilot CLI daily/blocks/weekly/monthly | SQLite 読み取り専用；`assistant_usage_events` の1行が API 呼び出し1回；`$COPILOT_HOME` を設定していればそのパス；`input_tokens` にキャッシュ分が含まれるため cache read/write を差し引いて集計；premium request 課金のためコストは推定しない |
| `~/Library/Application Support/kiro-cli/data.sqlite3`<br>`~/.kiro/sessions/cli/*.jsonl`<br>`~/.kiro/sessions/<ws>/<session>/messages.jsonl` | Kiro CLI daily/blocks/weekly/monthly | 2.20 以前の SQLite と 2.20+ / `--v3` の JSONL。どちらも実トークン数を記録しないため、input は毎ターン再送される累積会話テキストをバイト÷4 で**推定**。`usage_summary` のクレジットは USD に換算しない。`/clear`・圧縮で消えた SQLite 会話の集計済みトークンはアプリ再起動まで数え続ける。`$KIRO_CLI_HOME` と `$KIRO_HOME` に対応 |
| `~/.pi/agent/sessions/**/*.jsonl` | Pi Agent daily/blocks/weekly/monthly | 全プロジェクトの保存済み usage を直接集計；`$PI_CODING_AGENT_DIR`・`$PI_CODING_AGENT_SESSION_DIR` override 対応；output には reasoning がすでに含まれるため二重計上しない；fork のコピーは entry ID で重複排除；記録されたコストを使用 |
| `~/.omp/agent/sessions/**/*.jsonl` | omp (oh-my-pi) daily/blocks/weekly/monthly | pi 形式セッション JSONL；すべての assistant `usage` イベントを合算（巻き戻した分岐も請求済みトークン）し、サブエージェントのセッションファイルも親に折り込まれないため合算対象；`$OMP_CODING_AGENT_DIR` を尊重；イベントごとの `cost` が記録されていればそのまま信頼；`bridge/` 以下の変換コピーは原本側で集計済みのため除外 |
| `~/.omo/agent/sessions/**/*.jsonl`<br>`~/.senpi/agent/sessions/**/*.jsonl` | omo (senpi) daily/blocks/weekly/monthly | senpi `docs/session-format.md` の pi 形式 JSONL；assistant usage、ネストした `toolResult.usage`、compaction/branch-summary usage を合算；output には reasoning が含まれる；`cacheWrite1h` は cache write に加算；`$OMO_CODING_AGENT_DIR` と `$SENPI_CODING_AGENT_DIR` を尊重；記録された `usage.cost` は価格見積もりでありサブスクリプション請求額ではない |
| `~/.aside/u/*/state.db` | Aside daily/blocks/weekly/monthly | SQLite のターン合計を読み取り専用で集計；削除済みターンはスキャンキャッシュのリセットまで集計を保持；記録されたコストのみ使用 |
| `~/.kimi-code/sessions/**/agents/*/wire.jsonl` | Kimi Code daily/blocks/weekly/monthly | すべての `usage.record`（リクエスト単位、`turn`・`session` スコープ）をメイン・サブエージェントの wire ファイル全体で合算；`$KIMI_CODE_HOME` と Kimi デスクトップのランタイムルートを尊重；`/fork` のコピーはレコード内容で重複除去；Kimi はコストを記録しないためコストは「なし」と表示 |
| `~/.local/share/devin/cli/sessions.db` | Devin CLI daily/blocks/weekly/monthly | SQLite を読み取り専用で参照；`message_nodes` の metrics とセッションのモデルを結合；input とキャッシュの各トークンは別集計；同じセッションの分岐コピーは message ID で重複除去；`$XDG_DATA_HOME` と追加スキャンフォルダに対応；コストは推定しない |
| Keychain（`Claude Code-credentials`、ほかの設定フォルダごとに `Claude Code-credentials-<hash>`）/ `<設定フォルダ>/.credentials.json` → `api.anthropic.com` | アカウントごとの Claude 公式 5h/週間 % | 非公式 endpoint；Keychain は**更新ボタンを押した時のみ**読み取り — 自動更新では読みません |
| `codex app-server` | Codex 公式 5h/週間 % | ローカル子プロセス；アカウント snapshot のみ、モデル turn なし |
| [PokéAPI](https://pokeapi.co/) — `pokeapi.co`, `graphql.pokeapi.co` | ポケモンの種・能力値・特性・技・進化 | ランタイム取得；ローカルキャッシュ、バンドルしない |
| `raw.githubusercontent.com/PokeAPI/sprites` | ポケモン・アイテムのスプライト | ランタイム取得；Application Support にキャッシュ、バンドルしない |
| `status.claude.com`, `status.openai.com` | プロバイダ障害バナー | statuspage の要約；表示専用 — 設定でオフにできます |
| `api.github.com` | アップデート確認 | 最新リリースのタグ；起動時、30分ごと、ポップオーバーを開いた時 |
| `github.com` のリリースアセット(`release-assets.githubusercontent.com` 経由) | アップデートのインストール | リリース zip と `.sha256`；新しいリリースをインストールする時のみ |

ログが**上記の既定パスの外**にある場合は、**設定 → 詳細 → 追加スキャンフォルダ**にそのフォルダを追加します。先にプロバイダーを選んでください — フォルダはそのプロバイダーだけが解析するので、Gemini 欄に Claude のログを指定するとトークンの帰属が壊れます。追加フォルダは既定の場所に*足すだけ*で、置き換えません。

## プライバシー & 権限

- **オンデバイス優先。** トークン使用量はローカルの Claude Code・Codex・Gemini CLI・Antigravity・OpenCode・Hermes Agent・Cursor・Grok CLI・Copilot CLI・Kiro CLI・Pi Agent・omp・omo・Aside・Kimi Code・Devin CLI データから直接読み取ります。使用量のアップロードも、モデルの推論実行も行いません。アカウントごとに Claude の使用量を分けるため、各設定フォルダの `history.jsonl` からはセッション id とプロンプト時刻だけを読み取ります。プロンプト本文は読まず、Mac の外にも送りません。
- **外部リクエスト。** 本アプリは完全オフラインではありません。15のホストに接続します — `pokeapi.co`・`graphql.pokeapi.co`（種・進化）、`raw.githubusercontent.com`（スプライト）、`api.anthropic.com`（Claude 公式の上限）、`claude.ai`（設定で claude.ai セッションキーを保存した場合の Claude 公式の上限 — そのキーのみ、プロンプトやプロジェクトのパスは送りません）、`cursor.com`（ローカルで Cursor にサインインしている場合の Cursor 使用量サマリー — セッション資格情報のみ、プロンプトやプロジェクトのパスは送りません）、`api2.cursor.sh`（Cursor 公式の月間 included usage — Bearer JWT のみ、IDE ログインと同じ資格情報）、`opencode.ai`（ローカルに OpenCode Go キーが接続されている場合の OpenCode Go 公式上限 — API キーのみ）、`cli-chat-proxy.grok.com`（Grok CLI にログインしている場合の Grok 公式クレジット上限 — アクセストークンのみ）、`cloudcode-pa.googleapis.com`・`daily-cloudcode-pa.googleapis.com`（Antigravity 公式の上限）と `oauth2.googleapis.com`（トークン更新）、`status.claude.com`・`status.openai.com`（障害バナー — 設定でオフ可）、`api.github.com`（アップデート確認）。**いずれのリクエストにも使用量ログ・プロンプト・プロジェクトのパスは含まれません** — 送られるのはリクエストそのものだけです（Cursor は Web ダッシュボードと同様に、自分の使用量の行を取得するためセッション Cookie を送信します）。
- **Keychain（任意）。** Claude OAuth 資格情報は**更新ボタンを押した時のみ**読み取ります（設定、またはポップオーバーの上限行）。自動更新では Keychain に触れないためパスワードのプロンプトは表示されず、`~/.claude/.credentials.json` があれば毎回読み直すので、`/login` でアカウントを切り替えても更新ボタンなしで追従します。トークンはメモリ上にのみ保持し、**アプリ自身の Keychain 項目は作成しません。** 資格情報ファイルが無い場合、上限はキャッシュされたトークンが期限切れになるか更新するまで以前の値のままです。設定でオフにすると上限セクションが非表示になります。Claude アカウントが複数ある場合、更新時にほかの設定フォルダの項目もフォルダごとに1回読み取り、プロンプトを拒否すると残りは尋ねません。
- **ポケモンのデータとアセット** はランタイムに PokéAPI から取得し、`~/Library/Application Support/PokeTokenBar/` にのみキャッシュされます。生成された個体値（IV・性別・特性・覚えている技など）は値が変わらないよう、ローカルのパートナーセーブに保存されます。アプリのバイナリおよびリリース成果物にポケモンのアセットは含まれません。

## コントリビューター

大小を問わずあらゆる貢献を歓迎します — ビルド・テスト・プルリクエストの方法は [CONTRIBUTING.ja.md](CONTRIBUTING.ja.md) をご覧ください。

[![Contributors](https://contrib.rocks/image?repo=chattymin/PokeTokenBar)](https://github.com/chattymin/PokeTokenBar/graphs/contributors)

## ライセンス & 免責

**MIT** — [LICENSE](LICENSE) を参照。MIT は本プロジェクトの**オリジナルソースコードのみ**を対象とし、アプリを通じてアクセスされる第三者の商標・アートワーク・データに関する権利を付与するものではありません。

PokeTokenBar は**非公式・非商用のファンプロジェクト**です。**任天堂、ゲームフリーク、クリーチャーズ、株式会社ポケモンとの提携・推奨・後援・承認はありません。**「ポケモン（Pokémon）」および関連する名称・キャラクター・画像は、各権利者の商標および著作物であり、本プロジェクトはポケモンの知的財産に対する所有権や権利を一切主張しません。

- **アプリのバイナリおよびリリース成果物にポケモンのアセットは含まれません。** ポケモンの種族データおよびスプライトは、公開されている [PokéAPI](https://pokeapi.co) から**実行時に**取得され、ユーザーの端末にローカルキャッシュされます。PokéAPI 経由で提供されるスプライト画像の権利は各権利者に帰属します。
- 本リポジトリのドキュメント（スクリーンショット/GIF）に表示されるポケモンの画像は、アプリの機能を説明する目的でのみ使用されています。
- 本アプリは**個人的・非商用の利用に限り**無償で提供されます。
- 権利者の方で本プロジェクトに懸念がある場合は、Issue を作成するかメンテナーまでご連絡ください。速やかに対応いたします。

*本プロジェクトは、いかなる保証もなく「現状のまま」提供されます。本免責事項は法的助言ではありません。*
