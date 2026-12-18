import Foundation

extension L {
    var friendAdd: String {
        t("파티에 넣기", "Add to party", "パーティに入れる", "Añadir al equipo", "Ajouter à l'équipe", "Adicionar à equipe", "Ins Team aufnehmen", "Добавить в команду")
    }
    var friendRemove: String {
        t("박스로 보내기", "Send to Box", "ボックスに送る", "Enviar a la Caja", "Envoyer dans la Boîte", "Enviar para a Caixa", "In die Box schicken", "Отправить в Коробку")
    }
    var friendLabel: String {
        t("파티", "In party", "パーティ", "En el equipo", "Dans l'équipe", "Na equipe", "Im Team", "В команде")
    }
    func friendPickerTitle(_ max: Int) -> String {
        t("파티에 넣을 포켓몬 (최대 \(max)마리)", "Add to your party (up to \(max))", "パーティに入れるポケモン(最大\(max)匹)",
          "Añadir a tu equipo (hasta \(max))", "Ajouter à ton équipe (jusqu'à \(max))", "Adicionar à sua equipe (até \(max))",
          "Ins Team aufnehmen (bis zu \(max))", "Добавить в команду (до \(max))")
    }
    var friendJoinsWithEggSwap: String {
        t("박스로 가는 포켓몬도 파티 칸에 그대로 남아요.",
          "The Pokémon heading to the Box keeps its party slot.",
          "ボックスに行くポケモンもパーティの枠にそのまま残ります。",
          "El Pokémon que va a la Caja conserva su hueco en el equipo.",
          "Le Pokémon qui part dans la Boîte garde sa place dans l'équipe.",
          "O Pokémon que vai para a Caixa mantém sua vaga na equipe.",
          "Das Pokémon, das in die Box geht, behält seinen Platz im Team.",
          "Покемон, который уходит в Коробку, остаётся в команде.")
    }
    var partyMain: String {
        t("메인", "Main", "メイン", "Principal", "Principal", "Principal", "Haupt", "Главный")
    }
    var partyMakeMain: String {
        t("메인으로", "Make main", "メインにする", "Hacer principal", "Mettre en principal", "Tornar principal", "Zum Haupt machen", "Сделать главным")
    }
    var partyMoveLeft: String {
        t("왼쪽으로", "Move left", "左へ", "Mover a la izquierda", "Déplacer à gauche", "Mover para a esquerda", "Nach links", "Влево")
    }
    var partyMoveRight: String {
        t("오른쪽으로", "Move right", "右へ", "Mover a la derecha", "Déplacer à droite", "Mover para a direita", "Nach rechts", "Вправо")
    }
    var partyFullEggSendsActiveToBox: String {
        t("파티가 꽉 차서 지금 포켓몬은 박스로 가요. 다른 파티 포켓몬은 그대로예요.",
          "Your party is full, so your current Pokémon goes to the Box. The rest of your party stays.",
          "パーティがいっぱいなので、今のポケモンはボックスに行きます。ほかのパーティはそのままです。",
          "Tu equipo está lleno: tu Pokémon actual va a la Caja. El resto del equipo se queda.",
          "Ton équipe est pleine : ton Pokémon actuel part dans la Boîte. Le reste de l'équipe reste.",
          "Sua equipe está cheia: seu Pokémon atual vai para a Caixa. O resto da equipe fica.",
          "Dein Team ist voll: Dein aktuelles Pokémon geht in die Box. Der Rest des Teams bleibt.",
          "Команда заполнена: текущий покемон уйдёт в Коробку. Остальные остаются в команде.")
    }
    var newEggTitle: String {
        t("🥚 새 알", "🥚 New egg", "🥚 新しいタマゴ", "🥚 Huevo nuevo", "🥚 Nouvel œuf", "🥚 Ovo novo", "🥚 Neues Ei", "🥚 Новое яйцо")
    }
    func newEggMovedReplaced(_ name: String, toBox: Bool) -> String {
        let object = KoreanParticle.object.attach(to: name)
        return toBox
            ? t("\(object) 박스로 보냈어요.", "\(name) went to the Box.", "\(name) をボックスに送りました。",
                "\(name) fue a la Caja.", "\(name) est parti dans la Boîte.", "\(name) foi para a Caixa.",
                "\(name) ist in die Box gegangen.", "\(name) отправлен в Коробку.")
            : t("\(object) 파티 빈 칸으로 옮겼어요.", "\(name) moved to a free party slot.", "\(name) をパーティの空き枠に移しました。",
                "\(name) pasó a un hueco libre del equipo.", "\(name) est passé à une place libre de l'équipe.",
                "\(name) foi para uma vaga livre da equipe.", "\(name) ist auf einen freien Teamplatz gewechselt.",
                "\(name) перешёл на свободное место в команде.")
    }
}
