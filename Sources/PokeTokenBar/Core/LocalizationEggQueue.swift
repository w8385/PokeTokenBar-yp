import Foundation

extension L {
    /// A hatch whose carried-over tokens grew the hatchling at once: names every form it reached and the last one.
    func notifHatchGrewBody(_ name: String, into forms: [String], graduated: Bool) -> String {
        let hatched = KoreanParticle.subject.attach(to: name)
        guard let final = forms.last else {
            return t("알에서 \(hatched) 태어나 바로 도감에 보존됐어요.",
                     "\(name) hatched and went straight to your Pokédex.",
                     "タマゴから \(name) が生まれ、すぐに図鑑に保存されました。",
                     "\(name) salió del huevo y fue directo a tu Pokédex.",
                     "\(name) est sorti de l'œuf et a rejoint directement ton Pokédex.",
                     "\(name) saiu do ovo e foi direto para a sua Pokédex.",
                     "\(name) ist geschlüpft und direkt in deinem Pokédex gelandet.",
                     "\(name) вылупился и сразу попал в Покедекс.")
        }
        let chain = forms.joined(separator: " → ")
        let into = KoreanParticle.direction.attach(to: chain)
        return graduated
            ? t("알에서 \(hatched) 태어나 바로 \(into) 진화하고 도감에 보존됐어요. 최종: \(final)",
                "\(name) hatched, evolved straight into \(chain) and went to your Pokédex. Final: \(final)",
                "タマゴから \(name) が生まれ、すぐに \(chain) に進化して図鑑に保存されました。最終: \(final)",
                "\(name) salió del huevo, evolucionó al instante a \(chain) y fue a tu Pokédex. Final: \(final)",
                "\(name) est sorti de l'œuf, a évolué aussitôt en \(chain) et a rejoint ton Pokédex. Final : \(final)",
                "\(name) saiu do ovo, evoluiu na hora para \(chain) e foi para a sua Pokédex. Final: \(final)",
                "\(name) ist geschlüpft, hat sich sofort zu \(chain) entwickelt und ist im Pokédex. Am Ende: \(final)",
                "\(name) вылупился, сразу эволюционировал в \(chain) и попал в Покедекс. Итог: \(final)")
            : t("알에서 \(hatched) 태어나 바로 \(into) 진화했어요.",
                "\(name) hatched and evolved straight into \(chain)!",
                "タマゴから \(name) が生まれ、すぐに \(chain) に進化しました！",
                "¡\(name) salió del huevo y evolucionó al instante a \(chain)!",
                "\(name) est sorti de l'œuf et a évolué aussitôt en \(chain) !",
                "\(name) saiu do ovo e evoluiu na hora para \(chain)!",
                "\(name) ist geschlüpft und hat sich sofort zu \(chain) entwickelt!",
                "\(name) вылупился и сразу эволюционировал в \(chain)!")
    }

    func eggsWaiting(_ count: Int) -> String {
        t("대기 중인 알 \(count)개", count == 1 ? "1 egg waiting" : "\(count) eggs waiting", "待機中のタマゴ \(count)個",
          count == 1 ? "1 huevo en espera" : "\(count) huevos en espera",
          count == 1 ? "1 œuf en attente" : "\(count) œufs en attente",
          count == 1 ? "1 ovo na fila" : "\(count) ovos na fila",
          count == 1 ? "1 Ei wartet" : "\(count) Eier warten", "Яиц в очереди: \(count)")
    }

    var eggQueueNote: String {
        t("지금 산 알은 줄을 서서, 지금 알이 깨면 하나씩 이어서 품어요.",
          "Eggs you get now wait in line and incubate one after another as each hatches.",
          "今手に入れたタマゴは順番待ちし、孵るたびに次を温めます。",
          "Los huevos que consigas ahora esperan en fila y se incuban uno tras otro.",
          "Les œufs obtenus maintenant attendent leur tour et sont couvés l'un après l'autre.",
          "Os ovos que você pegar agora esperam na fila e são chocados um após o outro.",
          "Eier, die du jetzt bekommst, warten in einer Reihe und werden nacheinander ausgebrütet.",
          "Новые яйца встают в очередь и высиживаются одно за другим.")
    }

    func eggsTotal(_ count: Int, _ total: String) -> String {
        t("\(count)개 · 합계 \(total)", "×\(count) · total \(total)", "\(count)個 · 合計 \(total)",
          "×\(count) · total \(total)", "×\(count) · total \(total)", "×\(count) · total \(total)",
          "×\(count) · gesamt \(total)", "×\(count) · всего \(total)")
    }

    func eggsConfirm(_ count: Int, _ eggName: String, _ total: String) -> String {
        t("\(eggName) \(count)개를 \(total)에 살까요?", "Buy \(count) × \(eggName) for \(total)?",
          "\(eggName)を\(count)個、\(total)で買いますか？", "¿Comprar \(count) × \(eggName) por \(total)?",
          "Acheter \(count) × \(eggName) pour \(total) ?", "Comprar \(count) × \(eggName) por \(total)?",
          "\(count) × \(eggName) für \(total) kaufen?", "Купить \(count) × \(eggName) за \(total)?")
    }

    func scoutQueueConfirm(_ speciesName: String) -> String {
        t("\(speciesName) 알을 줄에 세울까요?", "Put a \(speciesName) egg in line?",
          "\(speciesName) のタマゴを順番待ちに入れますか？", "¿Poner en fila un huevo de \(speciesName)?",
          "Mettre un œuf de \(speciesName) en attente ?", "Colocar um ovo de \(speciesName) na fila?",
          "Ein \(speciesName)-Ei in die Reihe stellen?", "Поставить яйцо \(speciesName) в очередь?")
    }

    func scoutUseAll(_ count: Int) -> String {
        t("\(count)장 한 번에", "Use \(count) at once", "\(count)枚まとめて", "Usar \(count) a la vez",
          "En utiliser \(count) d'un coup", "Usar \(count) de uma vez", "\(count) auf einmal", "Сразу \(count)")
    }

    var scoutBatchHint: String {
        t("한 줄이 티켓 한 장이에요. 줄마다 골라 둔 포켓몬을 눌러서 바꿀 수 있어요.",
          "Each row is one ticket. Tap a Pokémon to change that row's pick.",
          "1行がチケット1枚です。ポケモンをタップするとその行の選択を変えられます。",
          "Cada fila es un ticket. Toca un Pokémon para cambiar la elección de esa fila.",
          "Chaque ligne est un ticket. Touche un Pokémon pour changer le choix de la ligne.",
          "Cada linha é um ticket. Toque num Pokémon para trocar a escolha da linha.",
          "Jede Zeile ist ein Ticket. Tippe ein Pokémon an, um die Wahl der Zeile zu ändern.",
          "Каждая строка — один билет. Нажмите на покемона, чтобы сменить выбор строки.")
    }

    func scoutBatchRow(_ index: Int) -> String {
        t("티켓 \(index)", "Ticket \(index)", "チケット\(index)", "Ticket \(index)", "Ticket \(index)",
          "Ticket \(index)", "Ticket \(index)", "Билет \(index)")
    }

    func scoutBatchConfirm(_ count: Int) -> String {
        t("알 \(count)개 받기", count == 1 ? "Get 1 egg" : "Get \(count) eggs", "タマゴを\(count)個もらう",
          "Recibir \(count) huevos", "Recevoir \(count) œufs", "Receber \(count) ovos", "\(count) Eier erhalten",
          "Получить яиц: \(count)")
    }

    var hatchedWhileAway: String {
        t("자리를 비운 사이 태어났어요", "Hatched while you were away", "留守の間に生まれました",
          "Nacieron mientras no estabas", "Nés pendant ton absence", "Nasceram enquanto você estava fora",
          "Geschlüpft, während du weg warst", "Вылупились, пока вас не было")
    }

    func hatchDestination(_ destination: HatchRecord.Destination) -> String {
        switch destination {
        case .main:
            return t("키우는 중", "Raising", "育成中", "Criando", "En cours", "Criando", "Wird aufgezogen", "Растёт")
        case .party:
            return t("파티", "Party", "パーティ", "Equipo", "Équipe", "Equipe", "Team", "Команда")
        case .box:
            return t("박스", "Box", "ボックス", "Caja", "Boîte", "Caixa", "Box", "Коробка")
        case .graduated:
            return t("도감 보존", "Pokédex", "図鑑に保存", "Pokédex", "Pokédex", "Pokédex", "Pokédex", "Покедекс")
        }
    }
}
