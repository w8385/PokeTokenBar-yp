import Foundation

extension L {
    var ballCategory: String { t("볼", "Balls", "ボール", "Balls", "Balls", "Bolas", "Bälle", "Боллы") }

    var ballLabel: String { t("볼", "Ball", "ボール", "Ball", "Ball", "Bola", "Ball", "Болл") }

    var ballDefault: String {
        t("기본 볼", "Default ball", "いつものボール", "Ball normal", "Ball par défaut", "Bola padrão", "Standardball",
          "Обычный болл")
    }

    var ballDescription: String {
        t("홈 파티 칸의 볼이에요. 한 번 사면 계속 써요.",
          "A ball for Home's party slots. Buy once, use forever.",
          "ホームのパーティ枠のボール。一度買えばずっと使えます。",
          "Una Ball para el equipo en Inicio. Se compra una vez y no se gasta.",
          "Une Ball pour l'équipe de l'accueil. Achetée une fois, jamais consommée.",
          "Uma bola para a equipe no Início. Compra única, nunca se gasta.",
          "Ein Ball für das Team auf dem Startbildschirm. Einmal kaufen, nie verbraucht.",
          "Болл для команды на главном экране. Покупается один раз и не тратится.")
    }

    var ballNotWorn: String {
        t("아직 아무도 안 써요", "Not worn yet", "まだ誰も使っていません", "Nadie la lleva aún", "Portée par personne",
          "Ninguém está usando", "Noch von niemandem getragen", "Пока никто не носит")
    }

    var ballPutOn: String { t("씌우기", "Put on", "使う", "Poner", "Mettre", "Colocar", "Anlegen", "Надеть") }

    func ballWornBy(_ count: Int) -> String {
        t("\(count)마리가 쓰는 중", "Worn by \(count)", "\(count)匹が使用中", "La llevan \(count)", "Portée par \(count)",
          "Usada por \(count)", "Von \(count) getragen", "Носят: \(count)")
    }

    func ballName(_ ball: BallSkin) -> String {
        switch ball {
        case .poke: return t("몬스터볼", "Poké Ball", "モンスターボール", "Poké Ball", "Poké Ball", "Poké Bola", "Pokéball", "Покебол")
        case .great: return t("슈퍼볼", "Great Ball", "スーパーボール", "Super Ball", "Super Ball", "Grande Bola", "Superball", "Грейтбол")
        case .ultra: return t("하이퍼볼", "Ultra Ball", "ハイパーボール", "Ultra Ball", "Hyper Ball", "Ultra Bola", "Hyperball", "Ультрабол")
        case .master: return t("마스터볼", "Master Ball", "マスターボール", "Master Ball", "Master Ball", "Bola Mestra", "Meisterball", "Мастербол")
        case .premier: return t("프레미어볼", "Premier Ball", "プレミアボール", "Honor Ball", "Honor Ball", "Bola Premier", "Premierball", "Премьербол")
        case .luxury: return t("럭셔리볼", "Luxury Ball", "ゴージャスボール", "Lujo Ball", "Luxe Ball", "Bola de Luxo", "Luxusball", "Люксбол")
        case .dusk: return t("다크볼", "Dusk Ball", "ダークボール", "Ocaso Ball", "Sombre Ball", "Bola do Anoitecer", "Finsterball", "Даскбол")
        case .heal: return t("힐볼", "Heal Ball", "ヒールボール", "Sana Ball", "Soin Ball", "Bola de Cura", "Heilball", "Хилбол")
        case .quick: return t("퀵볼", "Quick Ball", "クイックボール", "Veloz Ball", "Rapide Ball", "Bola Rápida", "Flottball", "Квикбол")
        case .timer: return t("타이머볼", "Timer Ball", "タイマーボール", "Turno Ball", "Chrono Ball", "Bola de Tempo", "Timerball", "Таймербол")
        case .net: return t("넷트볼", "Net Ball", "ネットボール", "Malla Ball", "Filet Ball", "Bola de Rede", "Netzball", "Нетбол")
        case .dive: return t("다이브볼", "Dive Ball", "ダイブボール", "Buceo Ball", "Scuba Ball", "Bola de Mergulho", "Tauchball", "Дайвбол")
        case .nest: return t("네스트볼", "Nest Ball", "ネストボール", "Nido Ball", "Faiblo Ball", "Bola Ninho", "Nestball", "Нестбол")
        case .repeat: return t("리피드볼", "Repeat Ball", "リピートボール", "Acopio Ball", "Bis Ball", "Bola Repetida", "Wiederball", "Репитбол")
        case .level: return t("레벨볼", "Level Ball", "レベルボール", "Nivel Ball", "Niveau Ball", "Bola de Nível", "Levelball", "Левелбол")
        case .lure: return t("루어볼", "Lure Ball", "ルアーボール", "Cebo Ball", "Appât Ball", "Bola Isca", "Köderball", "Лурбол")
        case .moon: return t("문볼", "Moon Ball", "ムーンボール", "Luna Ball", "Lune Ball", "Bola Lunar", "Mondball", "Мунбол")
        case .friend: return t("프렌드볼", "Friend Ball", "フレンドボール", "Amigo Ball", "Copain Ball", "Bola Amigável", "Freundesball", "Френдбол")
        case .love: return t("러브러브볼", "Love Ball", "ラブラブボール", "Amor Ball", "Love Ball", "Bola do Amor", "Sympaball", "Лавбол")
        case .heavy: return t("헤비볼", "Heavy Ball", "ヘビーボール", "Peso Ball", "Masse Ball", "Bola Pesada", "Schwerball", "Хэвибол")
        case .fast: return t("스피드볼", "Fast Ball", "スピードボール", "Rapid Ball", "Speed Ball", "Bola Veloz", "Turboball", "Фастбол")
        case .sport: return t("콤페볼", "Sport Ball", "コンペボール", "Competi Ball", "Compet'Ball", "Bola Esportiva", "Turnierball", "Спортбол")
        case .safari: return t("사파리볼", "Safari Ball", "サファリボール", "Safari Ball", "Safari Ball", "Bola Safári", "Safariball", "Сафарибол")
        case .park: return t("파크볼", "Park Ball", "パークボール", "Parque Ball", "Parc Ball", "Bola Parque", "Parkball", "Паркбол")
        case .beast: return t("울트라볼", "Beast Ball", "ウルトラボール", "Ente Ball", "Ultra Ball", "Bola Ultra", "Ultraball", "Бистбол")
        case .dream: return t("드림볼", "Dream Ball", "ドリームボール", "Ensueño Ball", "Rêve Ball", "Bola dos Sonhos", "Traumball", "Дримбол")
        case .cherish: return t("프레셔스볼", "Cherish Ball", "プレシャスボール", "Gloria Ball", "Mémoire Ball", "Bola Preciosa", "Jubelball", "Чериш-бол")
        }
    }
}
