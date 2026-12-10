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
    var partyFullPickForEgg: String {
        t("파티가 꽉 찼어요. 박스로 보낼 포켓몬을 골라 주세요.",
          "Your party is full. Pick a Pokémon to send to the Box.",
          "パーティがいっぱいです。ボックスに送るポケモンを選んでください。",
          "Tu equipo está lleno. Elige un Pokémon para enviar a la Caja.",
          "Ton équipe est pleine. Choisis un Pokémon à envoyer dans la Boîte.",
          "Sua equipe está cheia. Escolha um Pokémon para enviar para a Caixa.",
          "Dein Team ist voll. Wähle ein Pokémon, das in die Box geht.",
          "Команда заполнена. Выбери покемона, который уйдёт в Коробку.")
    }
}
