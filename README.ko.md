<div align="center">

<img src="assets/icon.png" width="128" alt="PokeTokenBar 아이콘">

# PokeTokenBar

**당신의 AI 코딩 토큰을 포켓몬으로 — 메뉴바에서.**

[![Release](https://img.shields.io/github/v/release/w8385/PokeTokenBar-yp?color=444d56&label=release)](https://github.com/w8385/PokeTokenBar-yp/releases)
[![macOS](https://img.shields.io/badge/macOS-14%2B-0969da)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6-f05138)](https://swift.org)
[![License](https://img.shields.io/badge/license-MIT-3fb950)](LICENSE)
[![Sponsor](https://img.shields.io/badge/Sponsor-%E2%99%A5-ea4aaa?logo=githubsponsors&logoColor=white)](https://github.com/sponsors/chattymin)

<a href="https://trendshift.io/repositories/84522?utm_source=repository-badge&amp;utm_medium=badge&amp;utm_campaign=badge-repository-84522" target="_blank" rel="noopener noreferrer"><img src="https://trendshift.io/api/badge/repositories/84522" alt="chattymin%2FPokeTokenBar | Trendshift" width="250" height="55"/></a>
<a href="https://trendshift.io/repositories/84522?utm_source=trendshift-badge&amp;utm_medium=badge&amp;utm_campaign=badge-trendshift-84522" target="_blank" rel="noopener noreferrer"><img src="https://trendshift.io/api/badge/trendshift/repositories/84522/daily?language=Swift" alt="chattymin%2FPokeTokenBar | Trendshift" width="250" height="55"/></a>


[English](README.md) · **한국어** · [日本語](README.ja.md)

</div>

> [!NOTE]
> **PokeTokenBar-yp는 [chattymin/PokeTokenBar](https://github.com/chattymin/PokeTokenBar)(MIT)의 비공식 포크입니다.** 도감을 #1025까지 늘리고 [YPoke](bot/README.md) 슬랙 대결 봇을 더했습니다. 설치는 [이 포크의 릴리스](https://github.com/w8385/PokeTokenBar-yp/releases)에서 받습니다. 원본 프로젝트와 관계없고 원본에서 지원하지 않으니, 포크 문제는 원본이 아니라 여기에 올려 주세요.

PokeTokenBar는 당신이 이미 태우고 있는 AI 코딩 토큰(Claude Code · Codex · Gemini CLI · Antigravity · OpenCode · Hermes Agent · Cursor · Grok CLI · Copilot CLI · Kiro CLI · Pi Agent · omp · omo · Aside · Kimi Code · Devin CLI)을 macOS 메뉴바 속 자라나는 **포켓몬 companion**으로 바꿔줍니다. 토큰을 쓰면 알이 부화하고, 실제 진화 라인을 따라 진화하며, 최종 진화 후 도감에 졸업하고, 다시 새 알이 시작됩니다. companion 아래에는 정확한 사용량 트래커가 있습니다 — 오늘의 사용량·비용, 공식 5시간/주간 한도를 로컬 로그에서 직접 읽습니다.

> 토큰 사용량은 로컬 Claude Code·Codex·Gemini CLI·Antigravity·OpenCode·Hermes Agent·Cursor·Grok CLI·Copilot CLI·Kiro CLI·Pi Agent·omp·omo·Aside·Kimi Code·Devin CLI 데이터에서 직접 읽습니다(`totalTokens` = input + output + cache, 로컬 날짜) — 외부 CLI 불필요. 비공식·비상업 포켓몬 팬 프로젝트 — [라이선스 & 면책](#라이선스--면책) 참고.

## 왜

- **열어보는 게 즐거운 사용량 트래커.** 사용량이 포켓몬을 키웁니다 — 부화하고, 진화하고, 졸업해 도감을 채우죠. 이로치 한 마리가 다시 열어볼 이유가 됩니다.
- 오늘의 토큰 사용량과 비용을 한눈에 — 대시보드도, 브라우저 탭도 필요 없이.
- 공식 한도와 리셋 카운트다운을 추적합니다. OpenCode Go 사용량과 Grok CLI 구독 크레딧도 지원하며, 지원되는 5시간 한도에는 burn-rate 예측을 표시합니다.

<div align="center">
<img src="assets/screenshot-home.png" width="420" alt="팝오버 홈 — 포켓몬, 오늘 토큰, 일별 차트">
</div>

## 어떻게 자라나요

1. 🥚 **평소처럼 코딩하세요.** Claude Code·Codex·Gemini CLI·Antigravity·OpenCode·Hermes Agent·Cursor·Grok CLI·Copilot CLI·Kiro CLI·Pi Agent·omp·omo·Aside·Kimi Code·Devin CLI에서 태우는 토큰이 알을 품습니다 — 따로 돌릴 건 없어요.
2. 🐣 **부화.** [PokéAPI](https://pokeapi.co/)의 **1~9세대 모든 진화 계보(시작점 540종)**에서 공식 capture rate 가중으로 태어납니다 — 흔한 포켓몬은 자주, 전설은 부화 48번에 1번꼴. 650번부터는 Pokémon Showdown 움직이는 스프라이트를 씁니다. 부화한 포켓몬은 키우는 동안에도 **도감**에 바로 나타납니다. 부화마다 25종 성격 중 하나가 정해지고 — **아주 특별한 우연으론 ✨ 이로치가 태어납니다**.
3. ⚡ **진화.** 계속 코딩하면 실제 진화 트리(1/2/3단, 분기)를 따라 자라고, 단계마다 작은 연출이 반겨줍니다. 특이한 진화(개무소의 본체 뒤집기, 배리볼의 세 갈래, 피카츄 같은 친밀도 진화 등)는 앱이 확인할 수 있는 조건으로 옮겨 두었고, 도감 상세에서 원작 조건·이 앱의 조건을, 박스의 개체 상세에서 진행도를 볼 수 있어요. 낮과 밤은 실제 해가 아니라 시계 기준 10분마다 바뀌고(낮 :00~:09, 밤 :10~:19, 낮 :20~:29 …), 조건에는 "지금 낮 · 밤까지 7분"처럼 표시돼요. 홈에는 해와 달이 지나가는 작은 다이얼로 지금이 낮인지 밤인지와 바뀔 때까지 남은 분을 보여 줘요. 진화할 준비가 됐는데 조건이 안 맞으면 막힌 이유마다 한 번씩 도감을 확인하라는 알림이 가요.
4. 🎓 **졸업 & 수집.** 최종 진화 + 임계 도달 시 **도감**에 영구 보존됩니다 — 희귀할수록 오래 걸리고(헤비 유저 기준 기본 ≈3일 → 전설 ≈24일) — 새 알이 도착합니다.
5. 🍬 **한도 채우고 사탕 받기.** 5시간 또는 주간 사용량 한도를 다 채우면 **이상한 사탕**을 받아요 — 새 **가방** 탭에서 써서 현재 포켓몬을 키우세요.
6. 🛒 **상점에서 쓰기.** 그동안 사용한 토큰이 곧 재화입니다 — 새 **상점** 탭에서 **이상한 사탕**, 포켓몬 성격을 고른 성격으로 바꾸는 **민트**, 이로치 확률을 영구히 올리는 **이로치 부적**, 또는 지금 포켓몬을 놓아주고 다시 시작하는 알을 살 수 있어요. 알은 세 종류입니다 — 기본 **포켓몬 알**, 희귀 이상이 확정으로 나오는 **희귀 알**, 고급 이상이 확정으로 나오는 **고급 알**. 지역별(또는 전국) **스카우트 티켓**은 그 지역 포켓몬 10마리를 무작위로 보여 주고, 원하는 알을 직접 고르게 해 줘요. **볼**은 홈에서 파티 포켓몬이 들어 있는 볼 모습을 바꿔요.
7. 🔁 **동료와 교환하기.** 친구 탭에서 연결한 동료와 졸업한 포켓몬을 맞바꿔요(상대는 슬랙에서 수락). 박스의 개체 상세에서 바로 보낼 수도 있어요. **미라클 교환**에 올리면 대결 채널에서 먼저 자기 포켓몬을 고른 동료와 바로 바뀌어요. 고우스트·후딘처럼 통신 교환으로 진화하는 포켓몬은 이제 그 단계에서 멈추고, 교환하거나 상점의 **연결의끈**을 박스에서 쓰면 진화해요. 롱스톤(금속코트)·시드라(용의비늘)처럼 도구도 필요한 교환 진화는 박스의 개체 상세에서 그 도구를 먼저 지니게 해야 하고, 딱정곤·쪼마리는 서로 맞바꾸거나, 짝이 친구로 서 있을 때 연결의끈을 쓰면 진화해요.
8. 🗼 **배틀 타워 오르기.** YPoke를 연결하면 Lv50 포켓몬 세 마리로 연승에 도전할 수 있어요. 내 엔트리나 대여 포켓몬 셋으로 싸워요. 20번째와 50번째 배틀에서 타워 주인을 이기면 트로피를 받고, 번 BP는 교환소에서 써요. 동료들과 순위도 볼 수 있어요.

## 둘러보기

<table>
<tr>
<td width="45%" align="center"><img src="assets/floating-pet.gif" width="340" alt="바탕화면 플로팅 펫 — 호버 콜아웃과 우클릭 메뉴"></td>
<td width="55%" valign="middle">
<h3>🐾 바탕화면에 두기</h3>
파트너를 메뉴바 밖 바탕화면으로 꺼내 48~384px 원하는 크기로 둘 수 있어요. 호버로 오늘 사용량을 보고, 우클릭으로 메뉴를 열고, 드래그로 옮기세요. 알을 클릭하면 기도하고, 부화한 포켓몬을 클릭하면 쓰다듬어요. 클릭으로는 팝오버가 열리지 않아요. <b>우클릭 → 열기</b>(또는 메뉴바 아이콘)로 여세요. 한도 알림은 말풍선으로도 떠요.
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-pet-interactions-ko.png" width="300" alt="기도·쓰다듬기·삐침·에이전트 대기를 각각 렌더링한 펫 샘플"><br><small>실제 UI 컴포넌트 · 샘플 상태</small><br><br><img src="assets/screenshot-floating-friends.png" width="300" alt="플로팅 펫 옆에 선 친구 둘, 그중 하나 위에 뜬 하트"><br><br><img src="assets/screenshot-pet-xp-ko.png" width="300" alt="빠르게 다섯 번 클릭한 뒤 +250K XP 배지가 뜬 홈 스프라이트"><br><small>샘플 상태</small></td>
<td width="55%" valign="middle">
<h3>작은 반응이 있는 파트너</h3>
플로팅 펫 위로 포인터를 움직이거나 클릭해 쓰다듬고, 알을 클릭해 기도해 보세요. 작은 반응, 삐침, 가끔 나타나는 이벤트 말풍선을 볼 수 있어요. 친구는 펫 바로 옆에 살짝 겹쳐 서고, 친구를 쓰다듬으면 그 친구 위에 하트가 떠요. 이 상호작용은 연출이며 기도가 부화 확률이나 성장 보상을 바꾸지는 않습니다. 홈의 큰 스프라이트나 부화한 플로팅 펫을 클릭하면 실제로 자라고, 클릭은 매번 셉니다. 빠르게 누르면 +XP 배지 하나에 더해져요. 기도 30회마다 한마디와 함께 사용량을 새로고침할 수 있어요. 에이전트의 작업·입력 대기·완료 반응은 <a href="#에이전트-활동">수동 설정</a> 후 사용할 수 있어요.
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>메뉴바 속 파트너</h3>
움직이는 Gen-V 스프라이트가 오늘 토큰 합계(compact, 예: <code>200.7M</code>) 옆에 삽니다. 오늘 비용(<code>$</code>)이나 공식 한도 <code>%</code> 를 더하거나 — 전부 꺼서 캐릭터만 남길 수도 있어요.
<b>설정 → 메뉴바에 표시 → 포켓몬 성장률</b>을 켜면 알의 부화 또는 다음 진화·졸업까지의 진행률을 볼 수 있어요. 이상한사탕을 쓰면 바로 갱신되고, 대표 포켓몬을 고정해도 현재 키우는 파트너의 성장률을 표시합니다.
</td>
<td width="45%" align="center"><img src="assets/menubar.gif" width="240" alt="메뉴바"><br><img src="assets/screenshot-menu-growth-ko.png" width="240" alt="포켓몬 성장률을 표시한 메뉴바"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/shiny-banner.gif" width="340" alt="일반 vs 이로치"></td>
<td width="55%" valign="middle">
<h3>✨ 아주 드문 우연, 이로치</h3>
이로치는 메뉴바·홈 카드·진화 라인에서 전용 색으로 표시되고 진화를 거쳐도 유지됩니다. 도감 격자에서도 이로치로 보유한 종을 이로치 색과 ✨로 표시하며, 상세에서 보유한 일반·이로치 모습을 전환합니다. 안농의 격자 아이콘은 A를 유지하고 상세에서 문자와 색을 고릅니다. 전용 알림으로 부화 순간을 알려 줍니다.
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>채우고 싶어지는 도감</h3>
<b>도감</b>은 보유한 종을 한 칸으로 접어 4×4 배치로 한 페이지 16칸씩 보여 줍니다. 이름·번호 검색, 희귀도·이로치 필터와 정렬을 지원합니다. 마우스 휠·트랙패드 또는 클릭 영역을 넓힌 화살표로 페이지를 넘기세요. 홈 진화 라인의 수집한 포켓몬을 누르면 그 종의 페이지로 이동하고(홈의 큰 스프라이트를 누르면 대신 키워요), 뒤로가기는 보던 도감 페이지로 돌아옵니다. 이 페이지는 종에 대한 정보만 보여 주고, "박스에 N마리" 버튼으로 내가 가진 개체로 넘어갑니다.
<br><br>
<b>박스</b> 탭에는 키우는 포켓몬·친구·졸업한 포켓몬까지 내가 가진 모든 개체가 레벨, 이로치·성별 표시, 지닌 도구와 함께 나옵니다. 검색, 지역·등급·이로치·도구 필터, 정렬을 지원해요. 개체를 열면 능력치·성격·개체값·기술·진화 진행도와 큰 <b>지닌 도구</b> 칸이 나옵니다. 도구를 달고 바꾸고 떼는 곳은 여기뿐이고, 교환 중인 포켓몬은 잠겨요. 대결 탭·진화 카드·홈은 도구를 보여 주기만 하고 이곳으로 연결돼요.
</td>
<td width="45%" align="center"><img src="assets/screenshot-collection-pokedex-ko.png" width="300" alt="도감 — 종 하나가 한 칸"><br><br><img src="assets/screenshot-collection-box-ko.png" width="300" alt="박스 — 내가 가진 모든 개체와 레벨·지닌 도구"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-box-chips-ko.png" width="300" alt="격자 위에 지역·등급 칩이 있고 고급 등급을 고른 박스"></td>
<td width="55%" valign="middle">
<h3>박스도 지역·등급으로 골라 보기</h3>
박스 격자 위에 도감 머리처럼 칩 두 줄이 있어요. 위는 관동부터 팔데아까지 지역, 아래는 등급이에요. 칩의 숫자는 박스에 있는 개체 수예요. 칩을 누르면 걸러지고, 한 번 더 누르면 풀려요. 지역과 등급은 하나씩 고를 수 있고, 검색·필터 패널과 함께 걸려요. 지역은 지금 모습의 종을 따라가요. 롱스톤이 강철톤이 되면 성도로 세요.
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-dex-next-evolution-ko.png" width="300" alt="쓰다듬기 조건과 키우는 먹고자의 3/30 진행이 보이는 잠만보 도감 페이지"></td>
<td width="55%" valign="middle">
<h3>다음 진화가 보이는 도감</h3>
종의 도감 페이지에 그 종으로 오는 특수 진화와 그 종에서 나가는 특수 진화가 모두 나옵니다. 먹고자 페이지에는 "다음: 잠만보 · 쓰다듬기 30번"이 보여요. 키우는 포켓몬의 지금 모습이거나 그 포켓몬이 될 모습이면 카드에 3/30 같은 진행도가 나옵니다. 아직 없는 종의 페이지에도 같은 카드가 나와요. 홈에서 갈래가 있는 진화 라인의 <b>?</b>를 누르면 키우는 종의 페이지가 열리고, 갈래마다 조건이 나옵니다.
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-regional-dex-ko.png" width="300" alt="지방별 수집 수·완성 배지의 실제 UI 컴포넌트 샘플"><br><small>실제 UI 컴포넌트 · 샘플 상태</small></td>
<td width="55%" valign="middle">
<h3>지방을 완성하고 배지를 모으세요</h3>
도감을 <b>관동·성도·호연·신오·하나·칼로스·알로라·가라르·팔데아</b> 지방으로 좁혀 보유 종과 이로치 수를 확인하세요. 지방별 일반·이로치 도감, 안농 28가지 폼, 전국 1025종 수집에 완성 배지가 주어집니다. 배지는 수집 기록이며 부화 확률이나 성장을 바꾸지 않아요.
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-pokemon-forms-ko.png" width="300" alt="로토무 폼 선택기와 폼별 개체"><br><small>샘플 포켓몬으로 실제 UI를 로컬 렌더링한 이미지입니다.</small></td>
<td width="55%" valign="middle">
<h3>같은 종의 다른 모습까지 수집</h3>
로토무 가전, 쉐이미 랜드·스카이폼, 사철록 계절 모습, 안농 문자 등 지원하는 1~5세대 폼을 수집합니다. 도감에서 수집한 폼 수와 폼별 개체를 보고, 보유한 폼을 메뉴바·플로팅 펫의 대표로 고르세요. 동쪽 깝질무는 동쪽 트리토돈으로 진화하며, 모습은 저장·내보내기에도 유지됩니다. 타입·능력치·특성·기술은 기본형 데이터를 표시합니다.
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-provider-settings-ko.png" width="300" alt="도구별 추적을 켜고 끄는 설정 화면"></td>
<td width="55%" valign="middle">
<h3>설정에서 취향대로</h3>
<b>설정 → 추적할 프로바이더</b>에서 추적할 도구를 고르세요. 도구를 끄면 해당 프로바이더를 읽지 않고 탭·합계·포켓몬 성장·공식 한도 요청에서 제외합니다. 메뉴바 표시 항목, 새로고침 간격(1–15분/수동), 로그인 시 자동 시작, 사용량과 포켓몬 알림도 설정할 수 있어요. <b>한국어/영어/일본어/스페인어/프랑스어/포르투갈어/독일어/러시아어</b> UI를 지원하며 포켓몬 이름·정보에 번역이 없으면 영어를 사용합니다.
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🍬 한도를 채우면 이상한 사탕</h3>
5시간 또는 주간 사용량 한도를 다 채우면 <b>이상한 사탕</b>을 받습니다 — 5시간 한도당 1개, 주간 한도당 5개. 새 <b>가방</b> 탭에서 현재 포켓몬에게 써서 키우세요: 막히는 순간이 곧 성장하는 순간이 됩니다.
</td>
<td width="45%" align="center"><img src="assets/screenshot-bag-ko.png" width="300" alt="가방 속 이상한 사탕과 민트"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-shop-ko.png" width="300" alt="토큰 상점 — 민트·이상한 사탕·포켓몬 알·희귀 알·이로치 부적·고급 알"><br><br><img src="assets/screenshot-egg-swap-ko.png" width="300" alt="파티가 꽉 찼을 때 상점의 알과 가방의 보상 알 — 지금 포켓몬은 박스로 간다"></td>
<td width="55%" valign="middle">
<h3>🛒 사용량으로 돌아가는 상점</h3>
그동안 쓴 토큰이 곧 재화입니다. 수량과 총가격을 보고 소모품 여러 개를 한 번에 구매하세요. <b>이상한 사탕</b>은 현재 포켓몬을 키우고, <b>민트</b>는 성격을 고른 성격으로 바꿉니다. <b>이로치 부적</b>은 이로치 확률을 영구히 올립니다. 알은 세 가지입니다 — 기본 <b>포켓몬 알</b>, 희귀 이상 확정 <b>희귀 알</b>, 고급 이상 확정 <b>고급 알</b>을 고를 수 있고 등급 알에도 전설은 섞여 있습니다. 부화한 포켓몬을 키우는 중이면 새 알·스카우트·보상 알은 바로 1번 칸에 들어갑니다. 자리를 내준 포켓몬은 키운 만큼 그대로 파티 빈 칸으로 가고, 파티가 꽉 찼으면 박스로 갑니다. 어디로 갔는지는 펫 옆 한 줄로 알려 줍니다. 빈 가방에서는 버튼으로 바로 상점에 갈 수 있습니다.
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🥚 알은 줄을 서서 기다립니다</h3>
수량과 총가격을 보고 알을 한 번에 10개까지 살 수 있습니다. 스카우트 티켓도 한 화면에서 여러 장을 씁니다. 티켓마다 후보 한 줄이 나오고, 도감에 없는 포켓몬, 그다음 가장 희귀한 포켓몬이 미리 골라져 있어 한 번 누르면 전부 줄을 섭니다. 알을 품는 동안 얻은 알은 홈의 알 아래에 줄을 서고, 종이 정해진 알은 그 포켓몬이 보입니다. 알이 깨면 포켓몬은 키운 만큼 그대로 파티 빈 칸이나 박스로 가고, 다음 알을 알아서 품습니다. 앱을 열면 자리를 비운 사이 태어난 포켓몬을 한 번에 보여 줍니다. 같은 부화에서 진화하거나 도감에 보존된 포켓몬도 마지막 모습으로 나옵니다.
</td>
<td width="45%" align="center"><img src="assets/screenshot-egg-queue-ko.png" width="300" alt="자리를 비운 사이 태어난 포켓몬, 홈에서 품는 알 아래 줄 선 알, 상점의 알"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>⚔️ 쓰임새별로 묶인 대결 도구</h3>
상점과 가방의 <b>지닌 도구</b> 탭은 대결 도구를 공격 강화·타입 강화·내구·회복·선공·명중·급소·상태·반격·날씨·전용 도구 제목 아래 나눠 보여 줍니다. 상점에서는 두 번째 칩 줄에서 묶음 하나만 골라 볼 수 있습니다. 상점은 대결에서 효과가 있는 지닌 도구를 모두 팝니다. 타입 주얼과 위기에 먹는 열매부터 메모리, 카세트, 파워 계열 도구까지 있어요. 주얼은 한 번 쓰면 없어져서 20M이고, 파워 계열 도구나 검은철구처럼 지닌 포켓몬을 붙잡는 도구는 5M입니다.
</td>
<td width="45%" align="center"><img src="assets/screenshot-held-items-ko.png" width="300" alt="공격 강화·타입 강화 제목 아래 놓인 상점과 가방의 지닌 도구"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-shop-search-ko.png" width="300" alt="상점에서 구슬을 검색한 결과 — 생명의구슬과 불구슬플레이트가 원래 제목 아래 놓임"></td>
<td width="55%" valign="middle">
<h3>🔎 상점 전체 검색</h3>
칩 위의 검색창 하나로 모든 아이템·메가스톤·알·스카우트권·기술머신을 찾습니다. 이름은 앱의 여덟 개 언어 중 어느 것으로 써도 맞아서 "life orb"로도 생명의구슬이 나오고, 효과 설명은 지금 언어로 찾습니다. 결과는 어떤 칩을 골랐든 상점의 제목과 순서를 그대로 따르고, 검색창을 비우면 원래 화면으로 돌아갑니다.
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>⚪ 파티 포켓몬마다 고르는 볼</h3>
파티 포켓몬과 알은 모두 몬스터볼에서 시작해요. 상점의 <b>볼</b> 탭에서 슈퍼볼부터 마스터볼까지 볼 26종을 더 팔아요. 산 볼은 가방에 들어가고, 같은 볼을 여러 개 살 수 있어요. 포켓몬이나 알에 볼을 씌우면 가방에서 1개를 쓰고, 그 볼은 계속 그 포켓몬 거예요. 다른 볼로 바꾸면 새 볼 1개를 쓰고 쓰던 볼은 돌아오지 않아요. 몬스터볼로 되돌려도 돌려받는 건 없어요. 홈의 파티 볼을 우클릭하거나 파티 포켓몬 메뉴에서, 가방의 <b>씌우기</b>에서, 또는 박스의 개체 상세에서 볼을 골라요. 볼은 그 포켓몬이나 알을 따라가서, 자리를 옮기거나 박스에 가거나 부화·졸업해도 그대로예요. 배틀 화면은 그대로예요.
</td>
<td width="45%" align="center"><img src="assets/screenshot-default-ball-ko.png" width="300" alt="모두 몬스터볼에 들어 있는 홈 파티"><br><img src="assets/screenshot-ball-skins-ko.png" width="300" alt="마스터볼·퀵볼·러브러브볼·다크볼을 쓴 홈 파티"><br><img src="assets/screenshot-ball-shop-ko.png" width="300" alt="상점의 볼 탭과 가방의 볼"><br><img src="assets/screenshot-ball-consumable-ko.png" width="300" alt="보유 수가 보이는 상점 볼 카드와 볼 1개를 쓰는 볼 고르기"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>💥 공격 기술 효과가 모두 동작</h3>
대결과 체육관에서 모든 공격 기술이 제 효과를 냅니다. 풀죽음·화상 같은 추가 효과, 반동·흡수, 무릎차기가 빗나갔을 때 받는 데미지, 나이트헤드·분노의앞니 같은 고정 데미지, 일격필살, 무게·HP·스피드에 따라 바뀌는 위력, 솔라빔·공중날기 같은 2턴 기술, 역린과 조이기 기술, 기습·속이다, 속임수·바디프레스, 미래예지, 방어를 뚫는 페인트까지 동작합니다. <b>자연의은혜</b>와 <b>내던지기</b> 두 개만 빠져서 아무 일도 하지 않습니다. 열매·도구별 위력 데이터가 앱에 없기 때문입니다. 위력이 효과로 정해지는 기술은 기술머신 상점과 기술 선택에서 <b>위력 —</b>로 보이고, 상점에 자이로볼·일렉트릭볼·안다리걸기·기사회생 등 기술머신 14개가 새로 들어왔습니다. 특성도 대결에서 모두 동작합니다. 특성 281개가 제 효과를 내고, 나머지는 이 1대1 대결 방식에서 효과가 없습니다. 배틀스위치·달마모드 같은 폼 변화는 리플레이에도 보입니다.
</td>
<td width="45%" align="center"><img src="assets/screenshot-set-power-tms-ko.png" width="300" alt="기술머신 상점에서 볼을 검색한 결과 — 웨더볼은 위력 50, 자이로볼과 일렉트릭볼은 위력 —"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>📊 공식 한도, 이제 Antigravity 도</h3>
Antigravity 2.0 과 IDE 가 추정치가 아닌 실제 할당량을 보고합니다. Gemini 모델군과 Claude &amp; GPT 모델군이 각각 <b>5시간</b>·<b>주간</b> 버킷과 리셋 카운트다운을 갖고, Claude Code·Codex 와 나란히 표시됩니다. 백그라운드에서는 토큰 파일을 읽고 OAuth 자격증명을 자동 갱신할 수 있습니다. 수동 갱신은 Keychain에 접근할 수 있습니다.
</td>
<td width="45%" align="center"><img src="assets/screenshot-antigravity-limits-ko.png" width="300" alt="Antigravity 공식 한도 — 모델군별 5시간·주간 버킷"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-scan-folders-ko.png" width="300" alt="설정 → 고급의 추가 스캔 폴더"></td>
<td width="55%" valign="middle">
<h3>📁 로그가 엉뚱한 데 있다면 직접 지정</h3>
어떤 도구가 세션을 기본 경로 밖에 둔다면 <b>설정 → 고급</b>에서 직접 루트를 추가하세요 — 콤마·줄바꿈 구분, <code>*</code> 와일드카드, 지금 몇 개 폴더가 걸리는지 실시간 표시. 프로바이더마다 목록이 따로라 한 도구의 폴더가 다른 도구의 파서로 넘어가지 않고, 추가한 경로는 기본 경로를 대체하는 게 아니라 더해집니다.
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🔑 Keychain 없이 공식 한도</h3>
캐시된 한도 토큰이 만료되면 공식 Claude 한도가 갱신을 누를 때까지 멈추고, 그 갱신이 Keychain 암호 팝업을 띄울 수 있었습니다. 대신 <b>설정 → 고급</b>에 <b>claude.ai 세션 키</b>를 붙여넣으세요 — 한도를 claude.ai 에서 바로 읽어 Keychain 을 아예 건드리지 않고, 자동 폴링이 최신 상태를 유지하며, 저장하는 순간 키를 검증합니다.
</td>
<td width="45%" align="center"><img src="assets/screenshot-session-key-ko.png" width="300" alt="설정 → 고급의 claude.ai 세션 키"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-model-breakdown-ko.png" width="300" alt="Pi 의 모델별 토큰 내역"></td>
<td width="55%" valign="middle">
<h3>🧮 세션 로그 하나, 모델 여럿</h3>
Pi는 모델 여러 개를 세션 로그 하나로 흘려보낼 수 있습니다. 이제 사용량이 일률적인 "pi" 가 아니라 <b>실제 모델 id</b> 로 귀속되고, 하루에 여러 모델을 썼다면 팝오버가 오늘 토큰을 모델별로 큰 순서대로 풀어 보여줍니다.
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-pokemon-profile-ko.png" width="300" alt="빠른 동작·지닌 도구·기술이 보이는 박스 포켓몬 프로필"><br><br><img src="assets/screenshot-status-moves-ko.png" width="300" alt="레벨업 기술과 변화 기술 묶음이 보이는 기술 선택"><br><br><img src="assets/screenshot-move-order-ko.png" width="300" alt="카드로 나뉜 기술칸 네 개와 채워진 칸의 위·아래 화살표와 잊기 버튼"><br><br><img src="assets/screenshot-forget-moves-ko.png" width="300" alt="기술 하나를 잊어 세 개만 남고 네 번째 칸이 빈 리자몽"></td>
<td width="55%" valign="middle">
<h3>포켓몬마다 고유한 프로필</h3>
<b>박스</b>에서 포켓몬을 열면 레벨·성별·성격·특성·개체값·계산된 능력치·지닌 도구·기술을 확인할 수 있습니다. 종 설명과 특성·기술은 선택 언어로 표시하고, PokéAPI에 번역이 없으면 영어를 사용합니다.
<br><br>
<b>변화 기술</b>도 기술 선택의 별도 묶음으로 고를 수 있습니다. 레벨업·기술머신·알 기술로 배우면 나옵니다. 1대1 배틀에서 효과가 있는 9세대 변화 기술은 전부 작동합니다. 랭크 변화, 회복, 방어·대타출동, 상태이상, 도발·앙코르, 벽·함정·필드, 타입·특성·도구를 바꾸는 기술, 배턴터치 같은 교체 기술, 손가락흔들기 같은 기술을 불러오는 기술까지입니다. 싱글 배틀에서 아무 일도 하지 않는 몇 개는 기술 선택에 나오지 않습니다. 날려버리기·울부짖기, 묶는 기술(검은눈빛·블록·거미집·페어리록), 당신먼저·순서미루기, 헤롱헤롱·유혹, 와이드가드·지휘입니다. 배틀에서는 트레이너와 같은 규칙으로 씁니다.
<br><br>
기술칸은 칸마다 카드로 나뉩니다. 채워진 칸의 <b>▲/▼</b> 버튼을 누르면 위나 아래 칸과 자리를 바꿔서, 기술을 다시 고르지 않고 순서만 바꿀 수 있습니다. <b>⊖</b>(잊기) 버튼으로 칸을 비우면 남긴 기술로만 싸웁니다. 기술은 하나 이상 남습니다.
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>📚 파티 전원이 함께 자라요</h3>
파티에 있는 포켓몬은 메인만이 아니라 모두가 사용량으로 얻는 경험치를 전부 받아요. 토큰은 한 번만 쌓여요. 슬롯에서 기다리는 알은 품기 전까지 받지 않아요. 그림은 같은 파티의 사용 전과 후 박스예요.
<br><br>
메인이 아닌 파티 포켓몬은 경험치·레벨·친구·타입만 필요한 단계라면 그 자리에서 진화해요. 도구·교환·쓰다듬기·대결이 필요한 단계는 기다리고, 박스 화면에 다음 단계가 보여요. <b>학습장치</b>는 이제 팔지 않아요. 갖고 있던 학습장치는 상점 가격으로 지갑에 돌려드렸어요.
</td>
<td width="45%" align="center"><img src="assets/screenshot-party-growth-ko.png" width="300" alt="박스 화면 두 장. 같은 파티 여섯 마리의 사용 전과 후로, 모두 레벨이 올랐어요"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-stored-friends-ko.png" width="300" alt="보관 중인 이상해씨를 고를 수 있는 친구 선택과, 리자몽 옆을 걷는 이상해씨가 보이는 홈"></td>
<td width="55%" valign="middle">
<h3>🤝 박스 포켓몬도 함께 걸어요</h3>
졸업한 포켓몬뿐 아니라 박스에서 쉬는 포켓몬도 파티에 넣을 수 있어요. 선택 화면에는 <b>보관 중</b> 표시가 붙어요. 파티에 들면 지금 모습 그대로 홈과 플로팅 펫에서 대표 옆을 걸어요. 다시 키우면 그 포켓몬이 대표가 되고, 키우던 포켓몬은 그 포켓몬이 있던 볼이나 빈 볼로 옮겨요. 포켓몬 알이 올 때 여섯 칸 중 빈 칸이 있으면 지금 포켓몬은 그 칸으로 옮겨요.
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🎒 여섯 마리 파티</h3>
이제 포켓몬 여섯 마리와 함께 다녀요. 홈에 볼 여섯 칸이 보이고, 칸을 누르면 대표로 삼거나 순서를 옮기거나 박스로 보낼 수 있어요. 빈 칸을 누르면 박스에서 데려올 수 있어요. 알은 자기 칸을 써요. 칸마다 상점에서 산 볼을 씌울 수 있어요. 새 대표는 늘 첫 칸에 서고, 나머지는 제 칸을 지켜요. 파티가 가득 차 자리가 없을 때만 마지막 박스 포켓몬이 박스로 가요. 대표가 졸업하면 박스로 가고, 새 알이 그 칸에 들어와요. 파티가 가득 찼을 때 알이 오면 누구를 박스로 보낼지 고르고, 지금 포켓몬이 그 칸으로 옮겨요. 플로팅 펫은 파티 전체를 한 줄로 보여주고, 대표가 맨 앞에서 더 크게 서요. 설정이나 펫의 오른쪽 클릭 메뉴에서 다른 배치를 고를 수 있어요: 같은 크기 한 줄, 두 줄, 대표만. 파티 포켓몬을 끌어서 옮기고, 한 마리씩 숨기거나 크기를 바꿀 수 있어요. 이 설정은 파티가 바뀌어도 그 포켓몬을 따라가요.
</td>
<td width="45%" align="center"><img src="assets/screenshot-party-ko.png" width="300" alt="여섯 칸 파티가 보이는 홈: 리자몽이 맨 앞, 뒤로 박스 포켓몬 넷"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-lineup-actions-ko.png" width="300" alt="롱스톤의 파티 볼에 뜬 대결 엔트리에 넣기와, 파티 밖 가이오가 엔트리 줄의 파티에 넣기"></td>
<td width="55%" valign="middle">
<h3>🔥 파티와 대결 엔트리를 바로 오가요</h3>
파티는 자라고 대결 엔트리는 싸워요. 둘은 지금처럼 따로예요. 홈의 파티 볼을 누르면 <b>대결 엔트리에 넣기</b>나 <b>대결 엔트리에서 빼기</b>가 보여요. 파티 밖 엔트리 줄에는 <b>파티에 넣기</b>가 있어서 그 포켓몬도 자라게 할 수 있어요. 엔트리 규칙은 그대로예요. 최대 여섯 마리, 같은 종류는 한 마리, 같은 도구는 한 번, 교환 중인 포켓몬은 안 되고, 한 마리는 늘 남아요. 못 하면 버튼 아래에 이유가 보여요.
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>➡️ 진화가 막힌 포켓몬은 알아서 다음으로</h3>
경험치는 다 찼는데 다음 진화가 쓰다듬기·친구·도구처럼 내가 해야 하는 일을 기다릴 때가 있어요. 그러면 홈에 필요한 것과 넘어가기까지 남은 시간이 보여요. 30분 동안 앱을 열지 않으면 그 포켓몬은 진행 상황을 그대로 들고 박스로 가요. 다음 진화에 가장 가까운 박스 포켓몬이 이어서 자라고, 그런 포켓몬이 없으면 새 알이 와요. <b>계속 기다리기</b>를 누르면 진화할 때까지 그 포켓몬을 그대로 키워요.
<br><br>
박스에서 기다리던 포켓몬이 남은 단계 없이 다 자라면 알아서 졸업해 도감에 오르고, 파티 자리는 그대로예요. 자동으로 넘어가는 기능은 <b>설정 › 일반</b>에서 끌 수 있어요.
</td>
<td width="45%" align="center"><img src="assets/screenshot-move-on-ko.png" width="300" alt="쓰다듬기 30번이 필요한 먹고자와 박스로 가기까지 남은 시간, 계속 기다리기 버튼이 보이는 홈"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>✋ 진화는 내가 고를 때</h3>
<b>설정 › 일반</b>에서 <b>자동으로 진화</b>를 끄면 진화할 준비가 된 포켓몬이 홈과 박스 상세에서 <b>진화</b> 버튼을 띄우고 기다려요. 경험치는 계속 쌓이고, 진화의 돌·교환·이상한사탕·메가진화는 그대로 바로 진화해요.
</td>
<td width="45%" align="center"><img src="assets/screenshot-ready-to-evolve-ko.png" width="300" alt="진화 버튼과 진화 건너뛰고 졸업 버튼이 보이는, 진화할 준비가 된 파이리의 홈과 박스 카드"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-miracle-trade-ko.png" width="300" alt="미라클 교환에 올라간 이브이의 박스 상세와 내리기 버튼"></td>
<td width="55%" valign="middle">
<h3>✨ 미라클 교환</h3>
교환할 수 있는 포켓몬의 박스 상세에서 <b>미라클 교환에 올리기</b>를 누르면 YPoke 대결 채널에 카드로 올라가요. 카드에서 <b>교환하기</b>를 누르고 자기 포켓몬을 먼저 고른 동료와 바로 바뀌어요. 카드에는 누가 무엇을 받았는지 나오고, 두 사람 모두 DM을 받고, 두 포켓몬은 다른 교환처럼 도착해요. 한 번에 하나만 올릴 수 있어요. 올린 포켓몬은 다른 교환에 쓸 수 없고, 박스 상세나 카드의 <b>내리기</b>로 내릴 수 있어요. 24시간이 지나면 저절로 내려가요. 봇에 대결 채널이 설정돼 있을 때만 버튼이 보여요.
<br><br>
슬랙의 포켓몬 고르기 목록은 이제 겉모습이 같은 포켓몬을 성별·이로치·성격, 그다음 #2/#3으로 구분해요.
<br><br>
회사 밖에서도 슬랙 명령 <code>/파티</code>·<code>/박스</code>·<code>/가방</code>으로 대결 파티, 박스, 가방과 토큰 잔액을 나만 볼 수 있어요. 앱이 회사에서 마지막으로 동기화한 내용이에요. <code>/파티</code>에서는 대결 엔트리와 기술, 지닌 도구도 바꿀 수 있고(기술·도구 메뉴는 입력하는 대로 배울 수 있는 모든 기술과 지닐 수 있는 모든 도구를 찾아요. <code>/트레이닝</code>도 같아요), <code>/박스</code>에서 엔트리에 넣을 수 있어요. 바꾼 엔트리는 동료의 <code>/대결</code>에 바로 쓰이고, 앱은 다음에 회사에서 동기화할 때 받아요. <code>/상점</code>에서는 마지막 동기화 잔액에서 슬랙으로 산 만큼을 뺀 토큰으로 앱 상점 물건을 사요. 산 물건은 슬랙 엔트리에 바로 쓸 수 있고, 앱은 다음에 회사에서 동기화할 때 구매를 마쳐요. <code>/트레이닝</code>에서는 파티·박스 포켓몬에 민트·특성캡슐·특성패치·병뚜껑·흉내허브를 쓰고, 앱에서 진화할 수 있는 포켓몬은 연결의끈으로 진화시키고, 폼과 기술을 바꿔요. 가방 도구나 같은 잔액으로 써요. 바뀐 포켓몬은 동료의 <code>/대결</code>에 바로 쓰이고, 앱은 다음에 회사에서 동기화할 때 받아요. <code>/교환</code>에서는 박스 포켓몬으로 동료에게 교환을 제안하고 진행 중인 교환을 봐요. <code>/미라클</code>에서는 박스 포켓몬을 미라클 교환에 올리거나 내려요. 받은 포켓몬은 앱이 다음에 회사에서 동기화할 때 들어와요. 슬랙에서 엔트리에 넣거나 트레이닝한 포켓몬은 앱이 동기화한 뒤에 교환할 수 있어요.
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🧪 트레이너 팀처럼 특성·성격·개체값·폼 맞추기</h3>
체육관 트레이너의 팀이 갖출 수 있는 것은 내 팀도 갖출 수 있어요. <b>민트</b>는 이제 성격을 다시 굴리지 않아요. 홈이나 박스 페이지에서 성격 옆 <b>바꾸기</b>를 누르면 5×5 성격표가 열려요. 가로줄은 올리는 능력치, 세로줄은 내리는 능력치이고, 무보정 성격은 대각선에 있어요. 성격을 골라 확인하면 되고, 가방에 민트가 없으면 확인할 때 하나를 사서 바로 써요.
<br><br>
상점 육성 탭에 <b>특성캡슐</b>(다른 일반 특성으로), <b>특성패치</b>(일반 ↔ 숨겨진 특성), <b>은색병뚜껑</b>(개체값 하나를 31로), <b>금색병뚜껑</b>(개체값 여섯 개 모두)이 생겼어요. 폼을 바꾸는 중요한 도구는 써도 없어지지 않아요: <b>비추는거울</b>(화신폼 ↔ 영물폼), <b>유전자쐐기</b>(큐레무), <b>유대의고삐</b>(버드렉스), 그리고 아래의 <b>그라시데아꽃</b>·<b>로토무카탈로그</b>·<b>운석</b>. 폼의 타입·특성·능력치가 그대로 배틀에 나가요.
</td>
<td width="45%" align="center"><img src="assets/screenshot-nature-picker-ko.png" width="300" alt="5×5 성격표가 열린 롱스톤의 박스 페이지와 특성캡슐·특성패치·금색병뚜껑, 개체값마다 붙은 은색병뚜껑"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🌸 쉐이미·로토무·테오키스·케르디오의 폼 도구</h3>
<b>그라시데아꽃</b>은 쉐이미를 낮에는 스카이폼으로, 언제든 랜드폼으로 바꿔요. <b>로토무카탈로그</b>를 가지면 박스 페이지의 폼 메뉴에서 로토무의 가전 폼 다섯 가지 중 하나를 고를 수 있고, <b>운석</b>은 테오키스의 폼을 골라요. 로토무의 가전 기술은 폼에 따라 생겼다 사라져요. <b>케르디오</b>는 도구 없이도 배틀 기술에 <b>신비의칼</b>이 있으면 각오의 모습이 돼요.
</td>
<td width="45%" align="center"><img src="assets/screenshot-form-items-ko.png" width="300" alt="로토무카탈로그 옆 폼 메뉴가 워시로토무로 맞춰진 로토무의 박스 페이지"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🧿 폼을 바꾸는 지닌 도구</h3>
<b>원시의 구슬</b>, <b>오리진</b> 도구, <b>녹슨 검·방패</b>, <b>울트라네크로Z</b>, <b>플레이트</b>, <b>카세트</b>, <b>메모리</b>를 지닌 포켓몬은 홈·박스·배틀에서 그 폼의 스프라이트·타입·능력치로 보여요. 메가지가르드는 자기 스프라이트로 그려져요.
</td>
<td width="45%" align="center"><img src="assets/screenshot-held-item-forms-ko.png" width="300" alt="푸른구슬을 지닌 가이오가의 박스 페이지. 원시가이오가 스프라이트와 능력치로 그려진다"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🎀 겉모습만 다른 폼도 부화해요</h3>
비비용, 마휘핑, 트리미앙, 플라베베 계열, 시비꼬, 싸리용, 메테노, 호바귀·펌프진, 앤티크 데인차·포트데스 등이 자기 폼으로 부화하고, 도감 칸과 이로치 스프라이트도 따로 가져요. 움직이는 스프라이트가 없는 포켓몬은 정지 스프라이트로 보여요. 지닌 도구로 바뀌는 폼은 가방, 탑, 동료 행에서도 보여요.
</td>
<td width="45%" align="center"><img src="assets/screenshot-cosmetic-forms-ko.png" width="300" alt="슈퍼 사이즈 펌프진의 박스 페이지. 자기 스프라이트로 그려진다"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🌺 춤추새·네크로즈마·지가르데 폼을 바꿔요</h3>
<b>꿀</b> 네 가지로 춤추새의 스타일을 바꿔요. <b>N-솔라라이저</b>와 <b>N-루나라이저</b>는 가진 솔가레오·루나아라와 네크로즈마를 합체시켜요. <b>지가르데 큐브</b>는 지가르데를 10%폼·50%폼·스웜체인지로 바꿔요. 지가르다이트와 울트라네크로븀Z는 쓸 수 있는 폼에서도 작동해요. 알에서 합체한 큐레무·버드렉스·네크로즈마의 합체 폼은 더 이상 부화하지 않아요.
</td>
<td width="45%" align="center"><img src="assets/screenshot-nectar-forms-ko.png" width="300" alt="이글이글스타일 옆에서 하늘하늘스타일이 선택된 춤추새 박스 페이지"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🏝️ 리전폼이 알에서 나와요</h3>
알로라·가라르·히스이·팔데아 리전폼이 이제 그 계열의 알에서 나올 수 있어요. 그 계열 알 4개 중 1개꼴이고, 아직 모으지 못한 폼은 두 배로 잘 나와요. 리전폼은 자기 타입·능력치·특성·기술로 싸워요. 리전폼에서만 진화하는 포켓몬은 리전폼에서만 자라고, 페르시온·누오·포푸니라·데스니칸은 원래 모습에서만 자라요. 이미 진화한 포켓몬은 그대로예요.
</td>
<td width="45%" align="center"><img src="assets/screenshot-regional-forms-ko.png" width="300" alt="알로라 라이츄의 박스 페이지. 전기·에스퍼 타입과 고유 능력치가 보인다"></td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>🌱 흉내허브로 알 기술 배우기</h3>
기술 선택에서 기술머신 다음에 그 포켓몬의 공격 <b>알 기술</b>이 보여요. 그 포켓몬에 <b>흉내허브</b>를 쓰기 전까지는 잠겨 있어요. 허브 하나면 계속 배울 수 있고, 진화 전 모습의 알 기술도 들어가요. 기술 선택에서 <b>흉내허브 쓰기</b>를 누르거나 가방에서 쓰면 돼요. 가방에 없으면 확인할 때 하나를 사서 바로 써요.
</td>
<td width="45%" align="center"><img src="assets/screenshot-egg-moves-ko.png" width="300" alt="잠긴 알 기술 두 개와 흉내허브 필요, 흉내허브 쓰기 버튼이 보이는 리자몽의 기술 선택"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-battle-ko.png" width="300" alt="대결 탭 엔트리 — 나갈 순서대로 선 최대 여섯 마리"><br><br><img src="assets/screenshot-battle-held-item-ko.png" width="300" alt="도구를 가진 포켓몬만 보여 주는 엔트리 선택 화면의 가방 필터"><br><br><img src="assets/screenshot-gyms-ko.png" width="300" alt="체육관 관장·아지트·사천왕과 배지 케이스"></td>
<td width="55%" valign="middle">
<h3>⚔️ 체육관, 사천왕, 배지 케이스</h3>
<a href="bot/README.md">YPoke</a> 연결을 마치면 <b>대결</b> 탭은 하위 탭 셋으로 나뉘어요. <b>엔트리</b>에는 나갈 포켓몬을 최대 여섯 마리까지 순서대로 세우고, <b>배틀</b>에는 체육관이, <b>기록</b>에는 최근 대결이 있어요. 쓰러지면 다음 포켓몬이 나오고, 중간에 바꿀 수는 없어요. 같은 포켓몬은 한 마리만 세울 수 있고(폼과 메가진화도 같은 포켓몬으로 쳐요), 같은 도구도 한 마리만 들 수 있어요. 봇도 모든 대결에 이 두 규칙을 적용해요. <b>자동</b>이면 지금 키우는 포켓몬이 나가요. 줄마다 대결 레벨에서 실제로 싸우는 능력치를 보여 주고, 성격이 올리는 능력치에는 ↑, 내리는 능력치에는 ↓가 붙어요. 능력치와 타입은 그 개체의 폼을 따라요.
<br><br>
엔트리 슬롯을 열면 뜨는 선택 화면에서 가방 버튼으로 도구를 가진 포켓몬만 모아 볼 수 있습니다.
<br><br>
슬랙에서 동료와 겨루면(<code>/대결</code>) 결과 카드는 채널에, 턴 로그는 그 카드의 스레드에 올라가요. 맞붙는 포켓몬이 바뀔 때마다 로그에 두 포켓몬의 큰 그림이 나오고, 도전한 쪽이 왼쪽이에요.
<br><br>
<b>체육관</b>에는 지방마다 타입과 팀이 다른 관장 여덟 명이 두 줄로 있어요. 팀은 Lv50 이하로 맞춰 싸우고, 슬랙에는 아무것도 올라가지 않아요. 이기면 배지를 받고 기술머신을 받을 수도 있어요. 체육관 아래 <b>아지트</b>는 연달아 싸우는 연전이에요. 판마다 팀이 모두 회복되고, 지면 처음부터 다시 해요. 그 아래 <b>사천왕</b> 연전은 배지 여덟 개를 모으면 열려요. <b>배지 케이스</b>에서 지방별 배지를 볼 수 있어요.
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>▶️ 대결을 다시 보기</h3>
체육관 대결은 턴마다 다시 재생돼요. 기술·대미지·HP 바·양쪽에 남은 포켓몬을 볼 수 있고, 빨리 감기·다음 턴·건너뛰기로 결과까지 넘길 수 있어요. 기술 이름은 앱 언어로 나와요. 메가진화하거나 폼이 바뀐 포켓몬은 리플레이와 결과의 팀 줄에서 그 모습으로 나와요. 리플레이가 끝나면 건너뛰기 자리에 다음 할 일(예: 처음부터 다시) 버튼이 나와요.
</td>
<td width="45%" align="center"><img src="assets/screenshot-gym-replay-ko.png" width="300" alt="대결 도중에 멈춘 체육관 리플레이"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-tower-ko.png" width="300" alt="대결 탭 타워 하위 탭 — 23연승, 엔트리 포켓몬 셋, 37 BP와 도전 버튼"></td>
<td width="55%" valign="middle">
<h3>🗼 배틀 타워</h3>
대결 탭의 <b>타워</b> 하위 탭은 Lv50 3대3 연승 도전이에요. <b>내 엔트리</b>나 <b>대여</b>를 고르세요. 내 포켓몬 셋으로 싸우거나, 기술이 정해진 대여 포켓몬 셋을 빌려요. 배틀은 10판이 한 세트예요. 이기면 다음 배틀로 가고, 지면 도전이 끝나요. 최고 기록은 남아요. <b>20번째</b>와 <b>50번째</b> 배틀에서는 타워 주인이 기다려요. 이기면 트로피를 받아요. 대여로 싸울 때는 이길 때마다 꺾은 포켓몬 하나를 팀에 넣을 수 있어요.
<br><br>
이기면 <b>BP</b>를 받아요. BP는 타워의 교환소에서 쓰고, <b>전설 스카우트 티켓</b>도 여기서 팔아요. 동료 탭에서는 연결한 동료들의 타워 순위를 볼 수 있어요. 슬랙의 <code>/타워</code>는 최고 연승 순위를 채널에 올리고, 동료를 붙이면 그 사람의 기록을 올려요. 처음 타워 주인을 이겼을 때와 최고 기록을 세웠을 때도 대결 채널에 올라가요. 도전 버튼 아래 체크박스로 끌 수 있어요.
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>⏩ 타워 자동 진행</h3>
두 모드 모두 도전 버튼 위의 <b>자동 진행</b>을 켜면 도전이 이어져요. 이길 때마다 결과 화면이 리플레이를 보여 주고, 끝나면 다음 배틀을 시작해요. 대여로 싸울 때는 팀을 그대로 둬요. 지거나, 요청이 실패하거나, <b>멈추기</b>를 누르면 끝나고 마지막 결과가 화면에 남아요. 팝오버를 닫아도 계속 진행되고, 체크박스는 모드마다 기억해요.
</td>
<td width="45%" align="center"><img src="assets/screenshot-tower-auto-ko.png" width="300" alt="타워 결과 카드 — 자동 진행 중 · 24연승 줄과 멈추기 버튼"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-named-ko.png" width="300" alt="대결 탭 네임드 카드 — 연결한 동료와 도전 버튼, 한 명 옆의 트로피"></td>
<td width="55%" valign="middle">
<h3>🎯 네임드 고스트</h3>
대결 탭 하위 탭의 <b>네임드</b>에서 연결한 동료를 고르면, 그 동료가 마지막으로 올린 대결 엔트리와 Lv50으로 싸워요. 상대는 모르고 기록도 남지 않아요. 결과와 리플레이는 체육관 대결과 같아요. 그 동료를 처음 이기면 트로피를 받고, 동료 탭의 이름 옆에 보여요.
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-champion-finale-ko.png" width="300" alt="챔피언이 숨긴 파트너가 표시된 사천왕 연전과 그 파트너가 나오는 리플레이"></td>
<td width="55%" valign="middle">
<h3>👑 챔피언이 숨겨 둔 파트너</h3>
체육관 관장은 자기 지방의 자기 타입 포켓몬을 세 마리에서 여섯 마리까지 내보내요. 모두 좋은 기술 네 개와 도구를 들고 나와요. 챔피언은 그 지방의 전설 포켓몬을 데려오고, 파트너 하나를 더 숨겨 둬요. 연전에는 <b>+1 ?</b>로만 보이고, 앞의 여섯 마리가 모두 쓰러진 뒤에야 회복 없이 나와요.
</td>
</tr>
<tr>
<td width="55%" valign="middle">
<h3>✨ 숨겨진 강자</h3>
챔피언을 이기면 지방마다 사천왕 아래에 <b>숨겨진 강자</b>가 열려요. 여섯 마리와 정체를 숨긴 마지막 포켓몬을 상대로 한 번 싸워요. 처음 이기면 위력 100 이상의 기술머신, 그 지방 전설 포켓몬의 빛나는 알, 이상한사탕 16개, 그 지방의 전용 도구를 받고, 배지 케이스에 문장이 생겨요. 상점에서는 NPC 트레이너가 지닌 도구를 모두 팔아요. 주홍구슬·쪽빛구슬, 플레이트, 반감 열매, 펀치글러브 같은 것들이에요.
</td>
<td width="45%" align="center"><img src="assets/screenshot-hidden-boss-ko.png" width="300" alt="숨겨진 강자를 이기고 받은 첫 클리어 보상"></td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-growth-mode-ko.png" width="300" alt="활동 시간으로 맞춘 성장 기준 선택"></td>
<td width="55%" valign="middle">
<h3>토큰으로, 또는 시간으로 키우기</h3>
코딩 에이전트가 쓴 토큰으로 키울지, 키보드 앞에 있던 시간으로 키울지 고릅니다. 시간 모드에서는 활동하는 1초마다 성장 <b>25K</b>와 상점 토큰 <b>25K</b>가 쌓입니다. 5분 넘게 입력이 없거나 잠자기·화면 잠금 중에는 쌓이지 않습니다. 선택은 임시 변경이며 <b>저장</b>을 눌러야 적용됩니다. 이미 졸업시킨 진화 계보에서 다시 부화하면 <b>2배 빠르게</b> 자랍니다. 홈의 부화·성장 막대에 마우스를 올리면 사용량·목표와 진행률을 볼 수 있습니다.
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-activity-views-ko.png" width="300" alt="막대 차트의 기간 선택과 16주 활동 격자"></td>
<td width="55%" valign="middle">
<h3>원하는 방식으로 보는 활동</h3>
막대 차트 제목에서 <b>7일·14일·21일·이번 달</b>을 고르세요. 여러 도구를 쓰면 막대가 도구별로 쌓이고, 호버로 일별 합계와 도구별 내역을 확인합니다. <b>차트를 클릭</b>하면 <b>16주 활동 격자</b>로 전환되며, 격자는 막대 차트의 선택 기간과 별개로 표시돼요. 조용한 날에도 로컬에 저장된 기록과 이름이 붙은 회고 버튼을 볼 수 있고, 이틀 이상 사용하면 불꽃 배지에 연속 사용 일수가 나타납니다.
</td>
</tr>
<tr>
<td width="45%" align="center"><img src="assets/screenshot-quota-alignment-ko.png" width="300" alt="한눈에 읽는 한도"></td>
<td width="55%" valign="middle">
<h3>한눈에 읽는 한도</h3>
리셋 카운트다운에 실제 시각을 함께 표시하고, 모든 한도 행의 강조색 퍼센트를 오른쪽 끝에 정렬합니다. 설정에서 사용량·남은량을 고르면 숫자와 그래프가 모두 같은 기준으로 바뀝니다.
</td>
</tr>
</table>

## 이 밖에도

- **메뉴바 바로가기** — 우클릭·Control 클릭으로 오늘 요약, 새로고침, 도감, 설정, 플로팅 펫 표시·숨김, 종료 메뉴를 엽니다.
- **저전력 모드** — 메뉴바 애니메이션을 배터리 절약 품질로 계속 표시합니다.
- **재연결 시 새로고침** — 네트워크가 복구되면 사용량과 한도를 새로고침합니다.
- **대표 포켓몬** — 도감에서 보유한 종을 골라 현재 키우는 포켓몬과 별개로 메뉴바와 선택적 플로팅 펫에 고정. 고정 중에는 메뉴바가 알·부화·진화를 따라가지 않지만, 육성 과정은 Home에서 계속 확인할 수 있습니다.
- **애니메이션 품질** — 메뉴바 스프라이트와 플로팅 펫이 얼마나 부드럽게 움직일지 고릅니다(2.5 fps / 5 fps / 10 fps / 원본). 상시 표시되는 두 표면이 같은 설정을 씁니다. 기본값 2.5 fps는 이 설정이 생기기 전과 같은 프레임 레이트이고, 5 fps·10 fps는 배터리를 더 씁니다(실측 유휴 CPU 약 1.8% / 약 5.1%). "원본"은 플로팅 펫 스프라이트를 원래 프레임 간격(보통 20–30 fps, 팝오버와 같음)으로 재생하며 배터리를 더 씁니다. 메뉴바는 최대 10 fps로 유지되고, macOS 저전력 모드에서는 프레임 레이트가 계속 제한됩니다.
- **인터랙티브 플로팅 펫** — 호버로 오늘 사용량, 포인터나 클릭으로 쓰다듬기, 알 클릭으로 기도, 우클릭으로 메뉴(열기 포함)를 엽니다. 알림과 작은 이벤트는 말풍선으로 표시해요.
- **서비스별 탭** — Claude Code·Codex·Gemini CLI·Antigravity·OpenCode·Hermes Agent·Cursor·Grok CLI·Copilot CLI·Kiro CLI·Pi Agent·omp·omo·Aside·Kimi Code·Devin CLI 중 2개 이상 감지되면 작은 탭으로 상세를 서비스별 전환(오늘 합계는 통합 유지).
- **공식 한도** — Claude·Codex·Antigravity의 한도와 리셋 카운트다운, OpenCode Go의 5시간·주간·월간 사용량, Grok CLI의 주간 구독 크레딧을 확인하세요. 표시되는 한도는 도구의 로그인·구독 상태에 따라 달라집니다.
- **연속 사용 일수** — 이틀 이상 연속 사용하면 회고 버튼 옆 불꽃에 일수가 표시됩니다. 오늘 첫 사용으로 기록을 이어가기 전에는 회색으로 표시돼요.
- **스프라이트 복구** — 애니메이션 다운로드에 실패하면 대체 이미지를 유지하면서 자동으로 재시도합니다.
- **추가 스캔 폴더** — 기본 경로 밖에 있는 로그를 위해 프로바이더별로 스캔 루트를 더 지정 (설정 → 고급).
- **여러 Claude 계정** — 설정 폴더(`CLAUDE_CONFIG_DIR`)마다 따로 로그인한 Claude Code 계정은 공식 한도 아래에 각자의 탭이 생기고, 게이지·이상한 사탕·알림·오늘/이번 달 토큰을 따로 보여 줍니다. `~/.claude-*` 폴더와 export 된 `CLAUDE_CONFIG_DIR` 은 자동으로 찾고, 다른 위치는 설정 → 고급에서 추가합니다. `CLAUDE_SECURESTORAGE_CONFIG_DIR` 로 고정해 `.credentials.json` 만 있는 폴더도 찾습니다. 요청 제한에 걸린 계정은 탭이 남고, 언제 다시 갱신하는지 한 줄로 보여 줍니다. 메뉴바 한도 %·컴패니언 기분·예측은 마지막으로 사용한 계정을 따릅니다(설정 → 일반 → 추적할 Claude 계정). 계정마다 claude.ai 세션 키를 따로 넣을 수 있어(설정 → 고급), Keychain 없이도 그 계정의 한도가 계속 갱신됩니다.
- **소진 예측** — 현재 5시간 창이 100%에 도달할 시각 예측.
- **인앱 업데이트** — 포크 새 릴리스를 체크섬 확인 후 스스로 설치(자동 업데이트를 끄면 버튼 한 번), 설정에 현재 버전 표시.
- **사용량 돌아보기** — 주·월·연 단위의 포켓몬 도감 스타일 요약(합계·게이지·이전 기간 비교·최고의 날·최장 연속·졸업). 게이지에 마우스를 올리면 날짜와 축약하지 않은 토큰 수를 보고, 이번 주/이번 달/올해 버튼으로 현재 기간에 바로 돌아옵니다. 기록은 올해와 작년분을 로컬에 보관합니다.

- **로컬 저장 백업** — 자동 스냅샷과 손상 복구를 지원하며 설정에서 이전 저장 상태를 복원할 수 있습니다. 백업 기록은 접힌 상태로 시작하며 펼쳐서 확인합니다. **스냅샷 만들기**는 목록 밖에서 바로 사용할 수 있습니다.
- **포켓몬 폼 수집** — 1~5세대의 다른 폼을 수집하고 폼별 개체를 확인하며, 보유한 폼을 메뉴바·플로팅 펫의 대표로 고릅니다. 모습은 진화와 저장·내보내기에도 이어지고 기존 안농 문자 저장도 읽습니다. [폼 목록](docs/reference/pokemon-forms.md)을 참고하세요.
- **이상한 사탕 일괄 사용** — 여러 사탕을 한 번에 사용하고, 사용 전 성장 결과를 미리 볼 수 있습니다.
- **한도 사용 페이스** — 게이지의 경과 시간 표식과 6단계 색상으로 사용 속도를 확인합니다. 메뉴바 한도 비율도 같은 색상을 사용합니다.

<img src="assets/screenshot-usage-recap-ko.png" width="360" alt="선택한 기간의 사용량 돌아보기">

<small>위 홈·설정·폼·상점·가방·도감·다음 진화·박스·프로필·대결·타워·네임드·체육관·리플레이·챔피언·플로팅 친구·박스 친구·성장 기준·활동·지방 도감·펫 상호작용·회고 이미지는 샘플 데이터로 실제 UI를 로컬 렌더링한 이미지입니다. 체육관 이미지는 YPoke 봇의 관동 체육관 목록을 씁니다. 지방 도감·펫 보드는 별도로 렌더링한 실제 UI 컴포넌트를 조합했습니다. GIF는 설명용 데모이며 이전 배치를 보여줄 수 있습니다.</small>

## 에이전트 활동

플로팅 펫이 AI 코딩 에이전트의 상태를 따라 움직입니다. 에이전트가 일하는 동안 들썩이고, 입력이 필요하면 말풍선으로 부르고, 작업이 끝나면 마우스 커서 옆으로 달려옵니다. 에이전트는 URL 로 상태를 알립니다:

설정은 선택 사항이며 수동으로 진행합니다. PokeTokenBar가 에이전트 훅을 설치하거나 에이전트 설정 파일을 수정하지는 않습니다. 플로팅 펫과 **에이전트 활동에 반응**을 켜고 아래 훅을 추가하세요.

```text
poketokenbar://agent?state=<working|waiting|done|idle>[&label=<name>][&message=<text>]
```

- `label` 과 `message` 는 선택 사항입니다. URL 인코딩해서 넘기면 일반 텍스트로 표시됩니다. `label`(최대 24자)은 에이전트 이름이라, 여러 에이전트가 동시에 돌아도 각자 상태를 따로 가집니다. label 이 없으면 모든 이벤트가 하나의 에이전트로 처리됩니다.
- `working` 은 10분 동안 새 소식이 없으면 평소 상태로 돌아갑니다. `done` 은 약 6초 표시된 뒤 펫이 원래 자리로 돌아가고, `waiting` 은 그 에이전트의 다음 이벤트가 오거나 펫을 클릭할 때까지 남습니다.
- 에이전트가 여럿이면 질문이 먼저입니다. 말풍선에는 가장 최근에 기다리기 시작한 에이전트와 더 기다리는 수가 표시되고, 하나라도 일하는 동안 펫은 계속 들썩입니다. `done` 은 몇 초 동안 label 을 보여 준 뒤 이전 말풍선으로 돌아갑니다. 펫을 클릭하면 모든 질문이 지워지고, 알을 표시 중이면 기도하고 부화한 포켓몬이면 쓰다듬어요. 클릭으로는 팝오버가 열리지 않으니 우클릭 → 열기나 메뉴바 아이콘으로 여세요. label 은 최대 8개까지 추적합니다.
- 한도 알림 말풍선이 우선합니다. 동작 줄이기나 저전력 모드에선 움직이지 않고 말풍선만 띄웁니다.
- 플로팅 펫이 꺼져 있으면 아무 일도 일어나지 않습니다. 반응을 끄려면 **설정 → 플로팅 펫 → 에이전트 활동에 반응**.

**Claude Code** — 아래 내용을 `~/.claude/poketokenbar.sh` 로 저장합니다. 세션마다 프로젝트 폴더 이름을 label 로 붙이므로, 같은 폴더의 두 세션은 label 하나를 같이 씁니다. `pgrep` 은 앱을 종료한 뒤 훅이 앱을 다시 띄우지 않게 하고, `open -g` 는 터미널 포커스를 빼앗지 않습니다.

```sh
#!/bin/sh
# PokeTokenBar agent hook: sh ~/.claude/poketokenbar.sh <working|waiting|done>
# Labels the agent with the project folder name, percent-encoded (perl ships with macOS).
pgrep -xq PokeTokenBar || exit 0
label=$(printf %s "${CLAUDE_PROJECT_DIR##*/}" | perl -pe 's/([^A-Za-z0-9._~-])/sprintf("%%%02X", ord $1)/ge')
open -g "poketokenbar://agent?state=$1&label=$label" >/dev/null 2>&1
exit 0
```

그다음 `~/.claude/settings.json` 에 훅을 추가합니다. `Notification` 의 matcher 는 Claude Code 의 유휴 알림을 걸러 냅니다. 이게 없으면 턴이 끝날 때마다 "waiting" 말풍선이 남습니다. 턴을 중단하면(Esc) `Stop` 이 오지 않아, 10분 제한이 지나거나 `idle` 을 보낼 때까지 펫이 일하는 상태로 남습니다.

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

**다른 에이전트** — 훅이나 스크립트에서 URL 을 열면 됩니다. 예: `pgrep -xq PokeTokenBar && open -g 'poketokenbar://agent?state=done&label=my-app&message=Build%20passed' >/dev/null 2>&1 || true`

## 터미널에서 조작

앱이 켜져 있으면 `ptb` 명령으로 게임 상태를 보고 상점·출전 멤버·트레이닝을 실행할 수 있어요. 스크립트나 에이전트가 클릭 없이 플레이할 수 있습니다. 내 사용자만 여는 소켓으로 앱과 이야기하고, 네트워크 포트는 없어요. 설정 → 고급에 `ptb` 를 PATH 에 거는 줄이 있습니다.

<p align="center"><img src="assets/screenshot-terminal-control-ko.png" width="300" alt="설정 고급 탭 — ptb 명령 위치와 ln -s 줄을 복사하는 버튼"></p>

```sh
ptb status                     # 지갑, BP, 키우는 포켓몬, 알
ptb buy rare-candy 3           # 오늘 가격으로 상점에서 구매
```

앱의 모든 동작에 명령이 있어요. 설정과 세이브, 박스 관리, 알과 스카우트, 배틀과 교환까지요.

<p align="center"><img src="assets/screenshot-terminal-commands-ko.png" width="560" alt="터미널 세션 — ptb status, ptb eggs, ptb scout auto kanto 3, ptb tower fight -n 3, ptb settings get language 와 그 출력"></p>

전체 명령, `curl` API, 지금까지 지원하는 동작은 [docs/CONTROL.md](docs/CONTROL.md) 에 있어요.

## 지원 도구

| 도구 | 집계 범위 | 공식 한도 |
|---|---|---|
| **Claude Code** | 오늘 · 5시간 블록 · 주 · 월 | ✅ 5시간 / 주간 |
| **Codex** | 오늘 · 주 · 월 | ✅ 5시간 / 주간 |
| **Gemini CLI** | 오늘 · 주 · 월 | — |
| **Antigravity** | 오늘 · 5시간 블록 · 주 · 월 | ✅ 5시간 / 주간 |
| **OpenCode** | 오늘 · 5시간 블록 · 주 · 월 | ✅ 5시간 / 주간 / 월간 (OpenCode Go) |
| **Hermes Agent** | 오늘 · 5시간 블록 · 주 · 월 | — |
| **Cursor** | 오늘 · 5시간 블록 · 주 · 월 | — |
| **Grok Build CLI** | 오늘 · 5시간 블록 · 주 · 월 | ✅ 크레딧 한도 (주간) |
| **Copilot CLI** | 오늘 · 5시간 블록 · 주 · 월 | — |
| **Kiro CLI** | 오늘 · 5시간 블록 · 주 · 월 | — (추정치) |
| **Pi Agent** | 오늘 · 5시간 블록 · 주 · 월 | — |
| **omp** (oh-my-pi) | 오늘 · 5시간 블록 · 주 · 월 | — |
| **omo** (senpi) | 오늘 · 5시간 블록 · 주 · 월 | — |
| **Aside** | 오늘 · 5시간 블록 · 주 · 월 | — |
| **Kimi Code** | 오늘 · 5시간 블록 · 주 · 월 | — |
| **Devin CLI** | 오늘 · 5시간 블록 · 주 · 월 | — |

Grok 토큰 사용량은 Grok Build CLI의 로컬 세션 로그에서, 주간 구독 크레딧은 CLI에 저장된 로그인으로 읽습니다. 로그인이 만료되면 Grok CLI를 한 번 실행해 갱신하세요. OpenCode Go 한도는 OpenCode가 저장한 Go API 키를 사용합니다. Grok Bot의 클라우드 사용량과 해당 클라우드 구독 한도는 연동하지 않습니다.

모두 로컬에서 읽습니다 — 외부 사용량 CLI 불필요. 도구는 프로바이더 구현과 등록으로 추가합니다([CONTRIBUTING.ko.md](CONTRIBUTING.ko.md) 참고).

## 설치

### 요구사항

macOS 14+ (Apple Silicon 또는 Intel). 끝입니다 — 토큰 사용량은 로컬 Claude Code·Codex·Gemini CLI·Antigravity·OpenCode·Hermes Agent·Cursor·Grok CLI·Copilot CLI·Kiro CLI·Pi Agent·omp·omo·Aside·Kimi Code·Devin CLI 데이터에서 직접 읽으며 외부 사용량 CLI가 필요 없습니다.

### 설치 · 업데이트

이 포크의 릴리스 빌드는 **Apple Silicon 전용**입니다. 실행 중인 PokeTokenBar를 먼저 종료한 뒤:

```bash
curl -L https://github.com/w8385/PokeTokenBar-yp/releases/latest/download/PokeTokenBar-yp-arm64.zip -o /tmp/PokeTokenBar-yp.zip \
  && ditto -x -k /tmp/PokeTokenBar-yp.zip /Applications \
  && xattr -dr com.apple.quarantine /Applications/PokeTokenBar.app \
  && open /Applications/PokeTokenBar.app
```

업데이트해도 진행은 이어집니다. 세이브는 `~/Library/Application Support/PokeTokenBar`에 남습니다.
v2.5.7-yp7부터는 앱이 스스로 업데이트합니다. 새 릴리스가 나오면 팝오버가 닫혀 있을 때 설치하고 다시 엽니다. 설정 → 업데이트 → 자동 업데이트에서 끌 수 있습니다.

포크에는 Homebrew Cask가 없습니다. `chattymin/tap/poke-token-bar`는 포크 기능이 없는 원본 앱을 설치합니다.

### 브라우저로 받았다면

압축을 풀고 `PokeTokenBar.app`을 `/Applications`로 옮깁니다. ad-hoc 서명(공증 없음)이라 첫 실행 시 Gatekeeper가 "확인되지 않은 개발자" 경고를 띄웁니다. 아래 둘 중 하나로 한 번만 해제하면 됩니다.

- **Finder:** `PokeTokenBar.app`을 우클릭(또는 Control+클릭) → **열기** → 대화상자에서 **열기**를 다시 클릭.
- **터미널:** `xattr -dr com.apple.quarantine /Applications/PokeTokenBar.app`

### 소스 빌드

```bash
swift build                  # 디버그
swift test                   # 단위 테스트
./scripts/build-app.sh       # release → PokeTokenBar.app → /Applications
```

## 데이터 소스

| 소스 | 용도 | 비고 |
|---|---|---|
| `~/.claude/projects/**/*.jsonl`, `<설정 폴더>/projects/**/*.jsonl` | Claude Code daily/blocks/weekly/monthly | 직접 읽음; 메시지 id 로 중복제거; 증분 캐시 |
| `~/.claude.json`, `~/.claude-*/.claude.json` | Claude 계정: 로그인된 설정 폴더와 계정 이름 | `oauthAccount` 블록만 사용; export 된 `CLAUDE_CONFIG_DIR` 과 설정 → 고급의 폴더도 포함 |
| `~/.claude/history.jsonl`, `<설정 폴더>/history.jsonl` | 계정별 Claude 토큰; 마지막으로 사용한 계정 | 세션 id 와 프롬프트 시각만 읽고 프롬프트 내용은 읽지 않음; 새로 추가된 줄만 읽음 |
| `~/.gemini/tmp/**/chats/*.json(l)` | Gemini CLI daily/monthly | 세션 레코드(메시지별 `tokens`); 주간 = daily 합산 |
| `~/.gemini/antigravity/conversations/*.db`<br>`~/.gemini/antigravity-cli/conversations/*.db`<br>`~/.gemini/antigravity-ide/conversations/*.db` | Antigravity daily/blocks/weekly/monthly | SQLite 읽기 전용; Cascade protobuf blob 의 호출별 사용량; Antigravity 2.0/Core, CLI, IDE 모두 지원; Gemini 에 합산하지 않는 별도 프로바이더; 구독제라 비용은 추정하지 않음 |
| `~/.codex/sessions/**/*.jsonl` | Codex daily/monthly | `token_count` 이벤트; 주간 = daily 합산 |
| `~/.local/share/opencode/opencode.db` | OpenCode daily/blocks/weekly/monthly | SQLite 읽기 전용; 레거시 `storage/message` JSON도 지원 |
| `~/.hermes/state.db` | Hermes Agent daily/blocks/weekly/monthly | SQLite 읽기 전용; 세션 토큰 합계와 저장된 비용 |
| `~/Library/Application Support/Cursor/User/globalStorage/state.vscdb` | Cursor daily/blocks/weekly/monthly | SQLite 읽기 전용 폴백(`cursorDiskKV` 버블 엔트리의 `tokenCount`); 로그인 상태면 `cursor.com` 대시보드 API 가 기본 소스(개인정보 항목 참고) |
| `cursor.com`(대시보드 API) | Cursor daily/blocks/weekly/monthly | 비공식 JSON endpoint(`get-filtered-usage-events`); 세션은 `state.vscdb` 의 `cursorAuth/accessToken` 또는 `CURSOR_SESSION_TOKEN`; 프로바이더가 새로고침될 때마다 다시 가져옴; 네트워크 실패 시 계정별로 분리된 최대 6시간 이내의 디스크 캐시로 대체; `CURSOR_USAGE_API=0` 으로 비활성화 |
| `opencode.ai`(OpenCode Go 사용량 API) | OpenCode Go 공식 5시간 / 주간 / 월간 사용률 | opencode.ai 콘솔이 쓰는 비공식 JSON 엔드포인트(`/zen/go/v1/usage`); `opencode.db` 의 `credential` 테이블에 저장된 OpenCode Go API 키(없으면 `auth.json`)를 Bearer 로 사용; Go 키가 있을 때만 호출하고, 실패하면 한도만 숨김 |
| `cli-chat-proxy.grok.com`(Grok 결제 API) | Grok 공식 크레딧 한도(현재 기간) | Grok CLI `/usage` 화면이 쓰는 비공식 JSON 엔드포인트(`/v1/billing?format=credits`); `$GROK_HOME/auth.json`(기본 `~/.grok`)의 액세스 토큰을 Bearer 로 사용; 토큰을 직접 갱신하지 않아 로그인이 만료되면 Grok 을 한 번 실행하라고 안내; 실패하면 한도만 숨김 |
| `api2.cursor.sh`(대시보드 한도 API) | Cursor 공식 월간 included usage | Connect RPC `GetCurrentPeriodUsage`; `state.vscdb` 또는 `CURSOR_SESSION_TOKEN` 의 Bearer JWT; usage events 와 같은 비활성화 스위치 |
| `~/.grok/sessions/**/updates.jsonl` | Grok Build CLI daily/blocks/weekly/monthly | `turn_completed` 레코드(턴 단위 `usage`, 서버 보고 비용); `$GROK_HOME` 설정 시 그 경로; 서브에이전트 세션은 토큰이 부모 턴에 이미 포함돼 제외 |
| `~/.copilot/session-store.db` | Copilot CLI daily/blocks/weekly/monthly | SQLite 읽기 전용; `assistant_usage_events` 1행 = API 호출 1건; `$COPILOT_HOME` 설정 시 그 경로; `input_tokens` 에 캐시 프롬프트가 이미 포함돼 캐시 read/write 를 빼고 집계; premium request 과금이라 비용은 추정하지 않음 |
| `~/Library/Application Support/kiro-cli/data.sqlite3`<br>`~/.kiro/sessions/cli/*.jsonl`<br>`~/.kiro/sessions/<ws>/<session>/messages.jsonl` | Kiro CLI daily/blocks/weekly/monthly | 2.20 이전 SQLite + 2.20+/`--v3` JSONL; 어느 쪽도 실제 토큰 수를 저장하지 않아 input 은 매 턴 재전송되는 누적 대화 텍스트를 바이트÷4 로 **추정**; `usage_summary` 크레딧은 USD 로 바꾸지 않음; `/clear`·압축으로 지워진 SQLite 대화의 이미 집계된 토큰은 앱을 재시작하기 전까지 계속 집계; `$KIRO_CLI_HOME`·`$KIRO_HOME` 지원 |
| `~/.pi/agent/sessions/**/*.jsonl` | Pi Agent daily/blocks/weekly/monthly | 모든 프로젝트의 저장된 usage를 직접 집계; `$PI_CODING_AGENT_DIR`·`$PI_CODING_AGENT_SESSION_DIR` override 지원; output에는 reasoning이 이미 포함되어 별도 합산하지 않음; fork 복사본은 entry ID로 중복 제거; 기록된 비용 사용 |
| `~/.omp/agent/sessions/**/*.jsonl` | omp (oh-my-pi) daily/blocks/weekly/monthly | pi 포맷 세션 JSONL; 모든 assistant `usage` 이벤트를 합산(되돌린 분기도 이미 청구된 토큰)하고 서브에이전트 세션 파일도 부모에 합산되지 않으므로 함께 집계; `$OMP_CODING_AGENT_DIR` 지원; 이벤트별 `cost` 가 기록돼 있으면 그대로 신뢰; `bridge/` 아래 변환 사본은 원본이 이미 집계되므로 제외 |
| `~/.omo/agent/sessions/**/*.jsonl`<br>`~/.senpi/agent/sessions/**/*.jsonl` | omo (senpi) daily/blocks/weekly/monthly | senpi `docs/session-format.md` 의 pi 포맷 JSONL; assistant usage, 중첩 `toolResult.usage`, compaction/branch-summary usage 를 합산; output 에 reasoning 이 이미 포함; `cacheWrite1h` 는 cache write 에 더함; `$OMO_CODING_AGENT_DIR`·`$SENPI_CODING_AGENT_DIR` 지원; 기록된 `usage.cost` 는 가격 추정치이지 구독 청구액이 아님 |
| `~/.aside/u/*/state.db` | Aside daily/blocks/weekly/monthly | SQLite 턴 합계 읽기 전용; 삭제된 턴은 스캔 캐시 초기화까지 집계 유지; 기록된 비용만 사용 |
| `~/.kimi-code/sessions/**/agents/*/wire.jsonl` | Kimi Code daily/blocks/weekly/monthly | 모든 `usage.record`(요청 단위, `turn`·`session` 스코프)를 메인·서브에이전트 wire 파일 전체에서 합산; `$KIMI_CODE_HOME` 과 Kimi 데스크톱 런타임 루트 지원; `/fork` 사본은 레코드 내용으로 중복 제거; Kimi 는 비용을 기록하지 않아 비용은 '없음'으로 표시 |
| `~/.local/share/devin/cli/sessions.db` | Devin CLI daily/blocks/weekly/monthly | SQLite 읽기 전용; `message_nodes`의 metrics와 세션 모델을 연결; input과 캐시 토큰은 별도 집계; 같은 세션의 분기 사본은 message ID로 중복 제거; `$XDG_DATA_HOME`과 추가 스캔 폴더 지원; 비용은 추정하지 않음 |
| Keychain(`Claude Code-credentials`, 다른 설정 폴더마다 `Claude Code-credentials-<hash>`) / `<설정 폴더>/.credentials.json` → `api.anthropic.com` | 계정별 Claude 공식 5h/주간 % | 비공식 endpoint; Keychain 은 **갱신 버튼을 누를 때만** 읽음 — 자동 폴링은 읽지 않음 |
| `codex app-server` | Codex 공식 5h/주간 % | 로컬 자식 프로세스; 계정 snapshot만, 모델 turn 없음 |
| [PokéAPI](https://pokeapi.co/) — `pokeapi.co`, `graphql.pokeapi.co` | 포켓몬 종·능력치·특성·기술·진화 | 런타임 fetch; 로컬 캐시, 번들 안 함 |
| `raw.githubusercontent.com/PokeAPI/sprites` | 포켓몬·아이템 스프라이트 | 런타임 fetch; Application Support 에 캐시, 번들 안 함 |
| `status.claude.com`, `status.openai.com` | 프로바이더 장애 배너 | statuspage 요약; 표시 전용 — 설정에서 끌 수 있음 |
| `api.github.com` | 업데이트 확인 | 최신 릴리스 태그; 기동 시, 30분마다, 팝오버를 열 때 |
| `github.com` 릴리스 에셋(`release-assets.githubusercontent.com` 경유) | 업데이트 설치 | 릴리스 zip과 `.sha256`; 새 릴리스를 설치할 때만 |

로그가 **위 기본 경로 밖**에 있으면 **설정 → 고급 → 추가 스캔 폴더**에 그 폴더를 넣습니다. 프로바이더를 먼저 고르세요 — 폴더는 그 프로바이더만 파싱하므로, Gemini 칸에 Claude 로그를 넣으면 토큰이 잘못 귀속됩니다. 추가 폴더는 기본 위치에 *더해질* 뿐 대체하지 않습니다.

## 프라이버시 & 권한

- **온디바이스 우선.** 토큰 사용량은 로컬 Claude Code·Codex·Gemini CLI·Antigravity·OpenCode·Hermes Agent·Cursor·Grok CLI·Copilot CLI·Kiro CLI·Pi Agent·omp·omo·Aside·Kimi Code·Devin CLI 데이터에서 직접 읽습니다. 사용량을 업로드하거나 모델 turn을 실행하지 않습니다. Claude 사용량을 계정별로 나누려고 설정 폴더마다 `history.jsonl` 에서 세션 id 와 프롬프트 시각만 읽습니다. 프롬프트 내용은 읽지 않고 Mac 밖으로 보내지도 않습니다.
- **외부 요청.** 앱은 완전 오프라인이 아닙니다. 15개 호스트에 접속합니다 — `pokeapi.co`·`graphql.pokeapi.co`(종·진화), `raw.githubusercontent.com`(스프라이트), `api.anthropic.com`(Claude 공식 한도), `claude.ai`(설정에서 claude.ai 세션 키를 저장한 경우의 Claude 공식 한도 — 그 키만, 프롬프트·프로젝트 경로 없음), `cursor.com`(로컬에서 Cursor 에 로그인한 경우 Cursor 사용량 요약 — 세션 자격증명만, 프롬프트·프로젝트 경로 없음), `api2.cursor.sh`(Cursor 공식 월간 included usage — Bearer JWT만, IDE 로그인과 동일한 자격증명), `opencode.ai`(로컬에 OpenCode Go 키가 연결된 경우의 OpenCode Go 공식 한도 — API 키만), `cli-chat-proxy.grok.com`(Grok CLI 에 로그인한 경우의 Grok 공식 크레딧 한도 — 액세스 토큰만), `cloudcode-pa.googleapis.com`·`daily-cloudcode-pa.googleapis.com`(Antigravity 공식 한도)와 `oauth2.googleapis.com`(토큰 갱신), `status.claude.com`·`status.openai.com`(장애 배너 — 설정에서 끌 수 있음), `api.github.com`(업데이트 확인). **어느 요청에도 사용량 로그·프롬프트·프로젝트 경로는 담기지 않습니다** — 요청 자체만 나갑니다(Cursor 는 웹 대시보드와 동일하게 본인 사용량 행을 가져오기 위해 세션 쿠키를 보냅니다).
- **Keychain(선택).** Claude OAuth 자격증명은 **갱신 버튼을 누를 때만** 읽습니다(설정, 또는 팝오버의 한도 행). 자동 폴링은 Keychain 을 건드리지 않으므로 비밀번호 프롬프트가 뜨지 않고, `~/.claude/.credentials.json` 이 있으면 매 폴마다 다시 읽어 `/login` 으로 계정을 바꿔도 갱신 버튼 없이 따라갑니다. 토큰은 메모리에만 두며 **앱 자체 Keychain 항목은 만들지 않습니다.** 자격증명 파일이 없으면 캐시 토큰이 만료될 때까지(또는 갱신 버튼을 누를 때까지) 한도는 이전 값으로 남습니다. 설정에서 끄면 한도 섹션만 숨겨집니다. Claude 계정이 여러 개면 갱신할 때 다른 설정 폴더의 항목도 폴더마다 한 번씩 읽고, 프롬프트를 거절하면 나머지는 묻지 않습니다.
- **포켓몬 데이터와 에셋**은 런타임에 PokéAPI에서 받아오며 `~/Library/Application Support/PokeTokenBar/`에만 캐시됩니다. 생성된 개체값(IV·성별·특성·배운 기술 등)은 값이 변하지 않도록 로컬 파트너 세이브에 저장됩니다. 앱 바이너리와 릴리스 아티팩트에는 포켓몬 에셋이 포함되지 않습니다.

## 기여자

크기에 상관없이 모든 기여를 환영합니다 — 빌드·테스트·풀 리퀘스트 방법은 [CONTRIBUTING.ko.md](CONTRIBUTING.ko.md)를 참고하세요.

[![Contributors](https://contrib.rocks/image?repo=chattymin/PokeTokenBar)](https://github.com/chattymin/PokeTokenBar/graphs/contributors)

## 라이선스 & 면책

**MIT** — [LICENSE](LICENSE) 참고. MIT는 본 프로젝트의 **원본 소스 코드에만** 적용되며, 앱을 통해 접근하는 제3자의 상표·아트워크·데이터에 대한 권리는 부여하지 않습니다.

PokeTokenBar는 **비공식·비상업 팬 프로젝트**입니다. **Nintendo, Game Freak, Creatures Inc., The Pokémon Company와 제휴·보증·후원·승인 관계가 없습니다.** "포켓몬(Pokémon)"과 관련 명칭·캐릭터·이미지는 각 권리자의 상표 및 저작물이며, 본 프로젝트는 어떤 포켓몬 지식재산에 대해서도 소유권이나 권리를 주장하지 않습니다.

- **앱 바이너리와 릴리스 아티팩트에는 포켓몬 에셋이 포함되지 않습니다.** 포켓몬 종 데이터와 스프라이트는 공개 [PokéAPI](https://pokeapi.co)에서 **런타임에** 받아 사용자 기기에 로컬 캐시되며, PokéAPI를 통해 제공되는 스프라이트 이미지의 권리는 각 권리자에게 있습니다.
- 저장소 문서(스크린샷/GIF)에 보이는 포켓몬 이미지는 앱 기능 설명 목적으로만 표시됩니다.
- 본 앱은 **개인적·비상업적 용도로만** 무료 제공됩니다.
- 권리자께서 본 프로젝트에 대해 우려가 있으시면 이슈를 열거나 메인테이너에게 연락 주시면 신속히 대응하겠습니다.

*본 프로젝트는 어떠한 보증도 없이 "있는 그대로" 제공됩니다. 본 고지는 법률 자문이 아닙니다.*
