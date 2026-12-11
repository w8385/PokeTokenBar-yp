import Foundation

extension L {
    var autoEvolveSetting: String {
        t("자동으로 진화", "Evolve automatically", "自動で進化", "Evolucionar automáticamente",
          "Évoluer automatiquement", "Evoluir automaticamente", "Automatisch entwickeln",
          "Эволюционировать автоматически")
    }

    var autoEvolveSettingHint: String {
        t("끄면 진화할 준비가 된 포켓몬이 진화 버튼을 누를 때까지 기다려요. 경험치는 계속 쌓여요.",
          "Off: a Pokémon ready to evolve waits until you press Evolve. Its XP keeps adding up.",
          "オフにすると、進化できるポケモンは「進化」を押すまで待ちます。経験値はたまり続けます。",
          "Desactivado: un Pokémon listo para evolucionar espera a que pulses Evolucionar. Su EXP sigue sumando.",
          "Désactivé : un Pokémon prêt à évoluer attend que tu appuies sur Évoluer. Son EXP continue de monter.",
          "Desligado: um Pokémon pronto para evoluir espera até você tocar em Evoluir. A EXP continua somando.",
          "Aus: Ein Pokémon, das sich entwickeln kann, wartet, bis du auf Entwickeln drückst. Seine EP steigen weiter.",
          "Выкл.: готовый к эволюции покемон ждёт, пока вы не нажмёте «Эволюция». Опыт продолжает копиться.")
    }

    var readyToEvolve: String {
        t("진화할 준비가 됐어요", "Ready to evolve", "進化できます", "Listo para evolucionar", "Prêt à évoluer",
          "Pronto para evoluir", "Bereit zur Entwicklung", "Готов к эволюции")
    }

    var readyToEvolveHint: String {
        t("설정에서 자동 진화를 꺼 두었어요.", "Automatic evolution is off in Settings.", "設定で自動進化がオフです。",
          "La evolución automática está desactivada en Ajustes.",
          "L'évolution automatique est désactivée dans les Réglages.",
          "A evolução automática está desligada nos Ajustes.",
          "Automatische Entwicklung ist in den Einstellungen aus.", "Автоэволюция выключена в настройках.")
    }

    var evolveAction: String {
        t("진화", "Evolve", "進化", "Evolucionar", "Évoluer", "Evoluir", "Entwickeln", "Эволюция")
    }
}
