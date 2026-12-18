import Foundation

extension L {
    var terminalControlTitle: String {
        t("터미널에서 조작", "Control from the terminal", "ターミナルから操作", "Control desde la terminal",
          "Contrôle depuis le terminal", "Controle pelo terminal", "Steuerung über das Terminal", "Управление из терминала")
    }

    var terminalControlHint: String {
        t("ptb 명령으로 상태를 보고 상점·출전 멤버·트레이닝을 다룰 수 있어요. 앱이 켜져 있을 때만 이 Mac 안에서 동작해요.",
          "The ptb command reads your status and runs shop, lineup and training actions. It only works on this Mac while the app is running.",
          "ptb コマンドで状態を確認し、ショップ・出場メンバー・トレーニングを操作できます。アプリ起動中にこのMac内だけで動きます。",
          "El comando ptb lee tu estado y hace compras, alineación y entrenamiento. Solo funciona en este Mac con la app abierta.",
          "La commande ptb lit ton état et gère boutique, équipe et entraînement. Elle ne marche que sur ce Mac, app ouverte.",
          "O comando ptb lê seu status e faz compras, escalação e treino. Só funciona neste Mac com o app aberto.",
          "Der Befehl ptb liest deinen Status und führt Shop, Aufstellung und Training aus. Nur auf diesem Mac, solange die App läuft.",
          "Команда ptb показывает состояние и выполняет покупки, состав и тренировку. Работает только на этом Mac, пока открыто приложение.")
    }

    var terminalControlPathLabel: String {
        t("명령 위치", "Command", "コマンドの場所", "Comando", "Commande", "Comando", "Befehl", "Команда")
    }

    var terminalControlLinkHint: String {
        t("터미널에 붙여 넣으면 어디서나 ptb로 부를 수 있어요.", "Paste this in Terminal to run ptb from anywhere.",
          "ターミナルに貼り付けると、どこからでも ptb で呼べます。", "Pégalo en la Terminal para usar ptb desde cualquier carpeta.",
          "Colle ceci dans le Terminal pour lancer ptb de partout.", "Cole isto no Terminal para usar ptb de qualquer pasta.",
          "Füge das im Terminal ein, um ptb überall aufzurufen.", "Вставьте это в Терминал, чтобы вызывать ptb откуда угодно.")
    }

    var terminalControlMissing: String {
        t("이 빌드에는 ptb가 들어 있지 않아요. swift build --product ptb로 만들 수 있어요.",
          "This build has no ptb inside. Build it with swift build --product ptb.",
          "このビルドには ptb が入っていません。swift build --product ptb で作れます。",
          "Esta compilación no trae ptb. Créalo con swift build --product ptb.",
          "Cette version n'inclut pas ptb. Compile-le avec swift build --product ptb.",
          "Esta versão não traz ptb. Gere com swift build --product ptb.",
          "Dieser Build enthält kein ptb. Baue es mit swift build --product ptb.",
          "В этой сборке нет ptb. Соберите его командой swift build --product ptb.")
    }

    var copyButton: String {
        t("복사", "Copy", "コピー", "Copiar", "Copier", "Copiar", "Kopieren", "Копировать")
    }

    var copiedButton: String {
        t("복사됨", "Copied", "コピー済み", "Copiado", "Copié", "Copiado", "Kopiert", "Скопировано")
    }
}
