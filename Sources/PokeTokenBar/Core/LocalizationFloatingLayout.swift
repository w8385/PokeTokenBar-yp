import Foundation

extension L {
    var floatingLayoutLabel: String {
        t("배치", "Layout", "配置", "Disposición", "Disposition", "Disposição", "Anordnung", "Расположение")
    }
    var floatingLayoutRowMainLarge: String {
        t("한 줄 · 메인 크게", "One row, main large", "1列・メイン大きく", "Una fila, principal grande",
          "Une rangée, principal en grand", "Uma fileira, principal grande", "Eine Reihe, Haupt groß",
          "Один ряд, главный крупнее")
    }
    var floatingLayoutRowEqual: String {
        t("한 줄 · 같은 크기", "One row, same size", "1列・同じ大きさ", "Una fila, mismo tamaño",
          "Une rangée, même taille", "Uma fileira, mesmo tamanho", "Eine Reihe, gleich groß", "Один ряд, одного размера")
    }
    var floatingLayoutTwoRows: String {
        t("두 줄", "Two rows", "2列", "Dos filas", "Deux rangées", "Duas fileiras", "Zwei Reihen", "Два ряда")
    }
    var floatingLayoutMainOnly: String {
        t("메인만", "Main only", "メインだけ", "Solo el principal", "Principal seul", "Só o principal", "Nur Haupt",
          "Только главный")
    }
    var floatingLayoutHint: String {
        t("파티 포켓몬을 끌어서 옮겨요. 메인을 끌면 다 같이 움직여요.",
          "Drag a party Pokémon to move it. Dragging the main moves everyone.",
          "パーティのポケモンをドラッグして動かせます。メインをドラッグすると全員動きます。",
          "Arrastra un Pokémon del equipo para moverlo. Si arrastras al principal, se mueven todos.",
          "Fais glisser un Pokémon de l'équipe pour le déplacer. Le principal emmène tout le monde.",
          "Arraste um Pokémon da equipe para movê-lo. Arrastar o principal move todos.",
          "Zieh ein Team-Pokémon, um es zu verschieben. Ziehst du das Haupt-Pokémon, bewegen sich alle.",
          "Перетащите покемона из команды, чтобы сдвинуть его. Главный двигает всех.")
    }
    var floatingLayoutShow: String {
        t("보이기", "Show", "表示", "Mostrar", "Afficher", "Mostrar", "Zeigen", "Показывать")
    }
    var floatingLayoutHidePet: String {
        t("이 포켓몬 숨기기", "Hide this Pokémon", "このポケモンを隠す", "Ocultar este Pokémon", "Cacher ce Pokémon",
          "Ocultar este Pokémon", "Dieses Pokémon ausblenden", "Скрыть этого покемона")
    }
    var floatingLayoutShowAll: String {
        t("모두 보이기", "Show all Pokémon", "全員表示", "Mostrar todos", "Afficher tous", "Mostrar todos",
          "Alle zeigen", "Показать всех")
    }
    var floatingLayoutResetPosition: String {
        t("제자리로", "Reset position", "元の位置へ", "Volver a su sitio", "Remettre à sa place", "Voltar ao lugar",
          "Zurück an seinen Platz", "Вернуть на место")
    }
    var floatingLayoutResetPositions: String {
        t("모두 제자리로", "Reset all positions", "全員元の位置へ", "Volver todos a su sitio",
          "Tout remettre en place", "Voltar todos ao lugar", "Alle zurück an ihren Platz", "Вернуть всех на места")
    }
    var floatingLayoutSizeSmall: String {
        t("작게", "Small", "小", "Pequeño", "Petit", "Pequeno", "Klein", "Маленький")
    }
    var floatingLayoutSizeNormal: String {
        t("보통", "Normal", "普通", "Normal", "Normal", "Normal", "Normal", "Обычный")
    }
    var floatingLayoutSizeLarge: String {
        t("크게", "Large", "大", "Grande", "Grand", "Grande", "Groß", "Большой")
    }
    func floatingLayoutSlot(_ slot: Int) -> String {
        t("\(slot)번 칸", "Slot \(slot)", "\(slot)番目", "Hueco \(slot)", "Place \(slot)", "Vaga \(slot)",
          "Platz \(slot)", "Ячейка \(slot)")
    }

    func floatingLayoutPreset(_ preset: FloatingPetPreset) -> String {
        switch preset {
        case .rowMainLarge: floatingLayoutRowMainLarge
        case .rowEqual: floatingLayoutRowEqual
        case .twoRows: floatingLayoutTwoRows
        case .mainOnly: floatingLayoutMainOnly
        }
    }

    func floatingLayoutSize(_ size: FloatingPetMemberSize) -> String {
        switch size {
        case .small: floatingLayoutSizeSmall
        case .normal: floatingLayoutSizeNormal
        case .large: floatingLayoutSizeLarge
        }
    }
}
