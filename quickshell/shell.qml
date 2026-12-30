import Quickshell

ShellRoot {
    Notifications {
        id: notifService
    }

    Variants {
        model: Quickshell.screens

        Bar {
            required property var modelData
            screen: modelData
            notifications: notifService
        }
    }
}
