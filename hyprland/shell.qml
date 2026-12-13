//@ pragma Env QS_NO_RELOAD_POPUP=1
// Buscador de apps: calco de wofi (~/.config/wofi/style.css). Ver README.md.
// Abrir/cerrar: toggle.sh. Esc o clic fuera cierra.
//
// Ganchos de prueba (variables de entorno):
//   BUSCADOR_NOFOCUS=1     no toma el teclado
//   BUSCADOR_DRYRUN=1      no lanza nada, solo imprime el comando
//   BUSCADOR_ACTIVATE=1    (solo con DRYRUN) pulsa Enter al cargar
//   BUSCADOR_QUERY=texto   texto inicial
//   BUSCADOR_SEL=n         seleccion inicial
//   BUSCADOR_STATE=ruta    archivo de usos alternativo
//   BUSCADOR_DEBUG=1       imprime estado al cargar
//   BUSCADOR_SCREEN=salida monitor (lo pone toggle.sh; en pruebas con toggle.sh
//                          usar BUSCADOR_TEST_SCREEN=salida)
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import QtQuick
import "search.js" as Search
import "tile.js" as Tile

ShellRoot {
    PanelWindow {
        id: win

        readonly property bool noFocus: Quickshell.env("BUSCADOR_NOFOCUS") === "1"
        readonly property bool dryRun: Quickshell.env("BUSCADOR_DRYRUN") === "1"

        screen: Quickshell.screens.find(s => s.name === Quickshell.env("BUSCADOR_SCREEN")) ?? null
        implicitWidth: 520
        // [anim 1] alto segun resultados: 5 filas = 420, sin resultados = 1 fila
        property real panelH: 115 + 61 * Math.max(1, Math.min(5, results.length))
        Behavior on panelH {
            enabled: win.introT > 100
            NumberAnimation { duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.4 }
        }
        implicitHeight: Math.round(panelH)
        // anclado arriba para que el campo de busqueda no se mueva al encogerse
        anchors.top: true
        margins.top: Math.round(((screen?.height ?? 1080) - 420) / 2)
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        // mismo namespace que wofi: hereda blur, popin y hyprglass sin tocar config
        WlrLayershell.namespace: "wofi"
        WlrLayershell.layer: WlrLayer.Overlay
        // OnDemand + focus grab (no Exclusive): con Exclusive, Hyprland entrega
        // todos los clics a esta capa y "clic fuera" no se podria detectar
        WlrLayershell.keyboardFocus: noFocus || launching ? WlrKeyboardFocus.None : WlrKeyboardFocus.OnDemand

        property var seed: ({})   // usos de wofi (solo lectura)
        property var own: ({})    // usos propios
        readonly property var counts: {
            const out = Object.assign({}, seed);
            for (const id in own) out[id] = (out[id] || 0) + own[id];
            return out;
        }
        readonly property var apps: DesktopEntries.applications.values.filter(a => !a.noDisplay)
        readonly property var results: Search.rank(apps, input.text, counts)
        property int sel: 0
        property bool launching: false
        property point lastMouse: Qt.point(-1, -1)
        property real introT: 0   // ms desde la apertura (cascada de entrada)

        property bool closing: false
        property real outT: 0     // 0 abierto -> 1 cerrado

        onResultsChanged: {
            sel = 0;
            Qt.callLater(win.toTop);
        }
        onSelChanged: reveal()

        function toTop() {
            scroll.stop();
            list.positionViewAtBeginning();
        }
        // desplaza la lista (animado) lo justo para ver la seleccion
        function reveal() {
            const top = list.originY + sel * 61;
            let to = scroll.running ? scroll.to : list.contentY;
            if (top < to) to = top;
            else if (top + 61 > to + list.height) to = top + 61 - list.height;
            if (to === list.contentY && !scroll.running) return;
            scroll.stop();
            scroll.to = to;
            scroll.start();
        }
        // [anim 4] el icono vuela al mosaico donde caera la ventana
        property var world: null   // estado de Hyprland al abrir
        function toLocal(r) { return Qt.rect(r.x - dest.screen.x, r.y - dest.screen.y, r.w, r.h); }
        function flyOut(i) {
            const row = list.itemAtIndex(i);
            closing = true;
            grab.active = false;
            const ox = (dest.width - win.width) / 2, oy = win.margins.top;
            const at = row ? row.iconItem.mapToItem(stage, 0, 0) : Qt.point(win.width / 2 - 16, win.height / 2 - 16);
            ghost.x = ox + 20; ghost.y = oy + 20; ghost.width = 480; ghost.height = panel.height;
            flyer.x = ox + at.x; flyer.y = oy + at.y;
            flyer.source = row ? row.iconSource : "";
            if (row) row.iconItem.opacity = 0;
            dest.shown = 1;
            dest.moving = true;
            const guess = world ? Tile.predict(world, dest.screen.name) : null;
            if (dryRun) console.log("PREDICCION", dest.screen.name, JSON.stringify(guess));
            aim(guess ? toLocal(guess) : Qt.rect(ox + 20, oy + 20, 480, 380));
            panelOut.start();
            giveUp.start();
        }
        function aim(r) {
            ghost.x = r.x; ghost.y = r.y; ghost.width = r.width; ghost.height = r.height;
            flyer.x = r.x + (r.width - 32) / 2;
            flyer.y = r.y + (r.height - 32) / 2;
            flyer.scale = 3;
        }
        // la ventana real: se ajusta el mosaico a su sitio exacto
        function arrived(address) {
            giveUp.stop();
            finder.address = address;
            finder.running = true;
        }
        SequentialAnimation {
            id: panelOut
            NumberAnimation { target: stage; property: "opacity"; to: 0; duration: 220; easing.type: Easing.OutCubic }
            ScriptAction { script: win.visible = false }
        }
        SequentialAnimation {
            id: leave
            PauseAnimation { duration: 420 }
            NumberAnimation { target: dest; property: "shown"; to: 0; duration: 220 }
            ScriptAction { script: Qt.quit() }
        }
        Timer { id: giveUp; interval: 2500; onTriggered: leave.restart() }
        Connections {
            target: Hyprland
            enabled: win.launching
            function onRawEvent(event) {
                if (event.name === "openwindow" && giveUp.running)
                    win.arrived("0x" + event.data.split(",")[0]);
            }
        }
        Process {
            id: finder
            property string address: ""
            command: ["hyprctl", "-j", "clients"]
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        const c = JSON.parse(this.text).find(x => x.address === finder.address);
                        const r = c ? win.toLocal({ x: c.at[0], y: c.at[1], w: c.size[0], h: c.size[1] }) : null;
                        if (win.dryRun) console.log("REAL", JSON.stringify(r));
                        // en otro monitor: no mover nada, solo desvanecer
                        if (r && r.x >= 0 && r.x < dest.width && r.y >= 0 && r.y < dest.height) win.aim(r);
                    } catch (err) { console.warn("clients:", err); }
                    leave.restart();
                }
            }
        }
        Process {
            running: true
            command: ["sh", "-c", 'printf \'{"m":%s,"c":%s,"p":%s,"r":%s}\' "$(hyprctl -j monitors)" "$(hyprctl -j clients)" "$(hyprctl -j cursorpos)" "$(hyprctl -j workspacerules)"']
            stdout: StdioCollector {
                onStreamFinished: { try { win.world = JSON.parse(this.text); } catch (err) { console.warn("hyprctl:", err); } }
            }
        }
        Timer {
            interval: 500
            running: win.launching && win.dryRun && !!Quickshell.env("BUSCADOR_FAKEWIN")
            onTriggered: win.arrived(Quickshell.env("BUSCADOR_FAKEWIN"))
        }
        function close() {
            if (closing) return;
            closing = true;
            outAnim.start();
        }

        NumberAnimation { id: scroll; target: list; property: "contentY"; duration: 280; easing.type: Easing.OutCubic }
        NumberAnimation {
            id: outAnim
            target: win; property: "outT"; to: 1
            duration: 170; easing.type: Easing.InCubic
            onFinished: Qt.quit()
        }

        function move(step, wrap) {
            const n = results.length;
            if (n === 0) return;
            sel = wrap ? (sel + step + n) % n : Math.max(0, Math.min(n - 1, sel + step));
        }

        function activate(i) {
            const e = results[i];
            if (!e || launching || closing) return;
            launching = true;

            const next = Object.assign({}, own);
            next[e.id] = (next[e.id] || 0) + 1;
            store.setText(JSON.stringify(next));   // bloqueante: queda escrito antes de salir

            const cmd = [];
            if (e.runInTerminal) cmd.push("kitty", "--");
            for (let k = 0; k < e.command.length; k++) cmd.push(e.command[k]);

            flyOut(i);
            if (dryRun) {
                console.log("DRYRUN", e.id, "terminal=" + e.runInTerminal, JSON.stringify(cmd));
            } else if (e.runInTerminal) {
                const ctx = { command: cmd };
                if (e.workingDirectory) ctx.workingDirectory = e.workingDirectory;
                Quickshell.execDetached(ctx);
            } else {
                e.execute();
            }
        }

        // solo cuentan los objetos {id: numero positivo}; lo demas se ignora
        function parseCounts(text) {
            const out = {};
            try {
                const data = JSON.parse(text);
                if (Array.isArray(data)) return out;
                for (const id in data)
                    if (typeof data[id] === "number" && data[id] > 0) out[id] = data[id];
            } catch (err) {}
            return out;
        }

        FileView {
            id: store
            path: Quickshell.env("BUSCADOR_STATE") || Quickshell.statePath("counts.json")
            blockLoading: true
            blockWrites: true
            atomicWrites: true
            printErrors: false
        }
        FileView {
            id: wofiCache
            path: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/wofi-drun"
            blockLoading: true
            printErrors: false
        }

        Component.onCompleted: {
            own = parseCounts(store.text());
            try { seed = Search.parseWofiCache(wofiCache.text()); } catch (err) { console.warn("wofi-drun:", err); }
            input.text = Quickshell.env("BUSCADOR_QUERY") ?? "";
            input.forceActiveFocus();
            intro.start();
        }

        // carga el primer icono en el hilo principal: si el motor de iconos de KDE
        // se inicializa desde el hilo de carga asincrona, Qt tira dos warnings
        Image { visible: false; sourceSize: Qt.size(32, 32); source: Quickshell.iconPath("application-x-executable") }

        // clic fuera: Hyprland limpia el grab
        HyprlandFocusGrab {
            id: grab
            windows: [win]
            onCleared: win.close()
        }
        Timer {
            interval: 30
            running: !win.noFocus && win.backingWindowVisible
            onTriggered: grab.active = true
        }

        NumberAnimation { id: intro; target: win; property: "introT"; from: 0; to: 600; duration: 600 }

        // cubic-bezier(0.32, 0.72, 0, 1) de la animacion spring-in
        function springEase(x) {
            let lo = 0, hi = 1, t = x;
            for (let k = 0; k < 20; k++) {
                t = (lo + hi) / 2;
                const bx = 3 * (1 - t) * (1 - t) * t * 0.32 + t * t * t;
                if (bx < x) lo = t; else hi = t;
            }
            return 3 * (1 - t) * (1 - t) * t * 0.72 + 3 * (1 - t) * t * t + t * t * t;
        }
        Timer {
            interval: 700
            running: Quickshell.env("BUSCADOR_DEBUG") === "1"
            onTriggered: {
                console.log("screen", win.screen?.name, "size", win.width, win.height,
                            "focus", input.activeFocus, "grab", grab.active);
                console.log("apps", win.apps.length, "results", win.results.length, "sel", win.sel,
                            "contentY", list.contentY, "listH", list.height);
                console.log("top", JSON.stringify(win.results.slice(0, 8).map(a => [a.id, win.counts[a.id] || 0])));
                console.log("seed", JSON.stringify(win.seed), "own", JSON.stringify(win.own));
                console.log("unmatched", JSON.stringify(Object.keys(win.seed).filter(id => !DesktopEntries.byId(id))));
            }
        }
        Timer {
            interval: 300
            running: Quickshell.env("BUSCADOR_SEL") !== null && Quickshell.env("BUSCADOR_SEL") !== undefined
            onTriggered: win.move(Number(Quickshell.env("BUSCADOR_SEL")), false)
        }
        Timer {
            interval: 900
            running: win.dryRun && Quickshell.env("BUSCADOR_ACTIVATE") === "1"
            onTriggered: win.activate(win.sel)
        }

        // clic en el margen transparente de la superficie tambien cierra
        MouseArea { anchors.fill: parent; onClicked: win.close() }

        Item {
        id: stage
        anchors.fill: parent
        opacity: 1 - win.outT
        scale: 1 - 0.08 * win.outT
        transform: Translate { y: -14 * win.outT }

        // sombra 0 6px 14px rgba(0,0,0,.28), recortada bajo el panel como en CSS
        Canvas {
            id: shadowSrc
            width: 520; height: 200
            opacity: 0
            property bool done: false
            onPainted: if (!done) { done = true; shadow.source = toDataURL(); }
            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                // alpha objetivo a e px del borde desplazado: caida gaussiana
                const target = e => 0.28 / (1 + Math.exp(e / 2.4));
                let prev = 0;
                for (let e = 14; e >= -10; e--) {
                    const a = (target(e) - prev) / (1 - prev);
                    prev = target(e);
                    ctx.beginPath();
                    ctx.roundedRect(20 - e, 26 - e, 480 + 2 * e, height - 40 + 2 * e, 18 + e, 18 + e);
                    ctx.fillStyle = Qt.rgba(0, 0, 0, a);
                    ctx.fill();
                }
                ctx.globalCompositeOperation = "destination-out";
                ctx.beginPath();
                ctx.roundedRect(20, 20, 480, height - 40, 18, 18);
                ctx.fillStyle = "black";
                ctx.fill();
            }
        }

        BorderImage {
            id: shadow
            anchors.fill: parent
            border { left: 56; right: 56; top: 56; bottom: 62 }
        }

        // #outer-box
        Rectangle {
            id: panel
            anchors.fill: parent
            anchors.margins: 20
            radius: 18
            color: Qt.rgba(10/255, 10/255, 16/255, 0.42)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.16)

            InsetShine {
                anchors.fill: parent
                anchors.margins: 1
                radius: 17
                shineTop: Qt.rgba(1, 1, 1, 0.38)
                shineBottom: Qt.rgba(0, 0, 0, 0.20)
            }
            MouseArea { anchors.fill: parent }   // los clics dentro del panel no cierran

            // [anim 2]
            HoverHandler { id: hover }
            ClippingRectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: 17
                color: "transparent"
                Canvas {
                    width: 300; height: 300
                    x: hover.point.position.x - 150
                    y: hover.point.position.y - 150
                    opacity: hover.hovered ? 1 : 0
                    Behavior on x { SmoothedAnimation { velocity: -1; duration: 160 } }
                    Behavior on y { SmoothedAnimation { velocity: -1; duration: 160 } }
                    Behavior on opacity { NumberAnimation { duration: 280 } }
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        const g = ctx.createRadialGradient(150, 150, 0, 150, 150, 150);
                        g.addColorStop(0, "rgba(255,255,255,0.13)");
                        g.addColorStop(1, "rgba(255,255,255,0)");
                        ctx.fillStyle = g;
                        ctx.fillRect(0, 0, 300, 300);
                    }
                }
            }

            // #input (estado con foco)
            Rectangle {
                id: field
                property real shake: 0
                property real glow: 0
                x: 7 + shake; y: 7
                width: parent.width - 14
                height: 54
                radius: 12
                color: Qt.rgba(1, 1, 1, 0.09)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.10)

                // [anim 5] el borde se enciende al escribir
                Rectangle {
                    anchors.fill: parent
                    radius: 12
                    color: "transparent"
                    border.width: 1
                    border.color: "#1db954"
                    opacity: field.glow
                }
                NumberAnimation { id: glowAnim; target: field; property: "glow"; from: 0.9; to: 0; duration: 500; easing.type: Easing.OutCubic }
                SequentialAnimation {
                    id: wiggle
                    NumberAnimation { target: lens; property: "rotation"; to: -18; duration: 80 }
                    NumberAnimation { target: lens; property: "rotation"; to: 12; duration: 100 }
                    NumberAnimation { target: lens; property: "rotation"; to: 0; duration: 140; easing.type: Easing.OutBack }
                }
                // [anim 6]
                SequentialAnimation {
                    id: shakeAnim
                    NumberAnimation { target: field; property: "shake"; to: -9; duration: 45 }
                    NumberAnimation { target: field; property: "shake"; to: 8; duration: 70 }
                    NumberAnimation { target: field; property: "shake"; to: -5; duration: 60 }
                    NumberAnimation { target: field; property: "shake"; to: 3; duration: 50 }
                    NumberAnimation { target: field; property: "shake"; to: 0; duration: 40 }
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: 11
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.18)
                }
                InsetShine {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: 11
                    shineTop: Qt.rgba(1, 1, 1, 0.28)
                    shineBottom: Qt.rgba(0, 0, 0, 0.18)
                }

                // lupa de GtkSearchEntry
                Item {
                    id: lens
                    x: 15
                    width: 16; height: 16
                    anchors.verticalCenter: parent.verticalCenter
                    Rectangle {
                        x: 1; y: 1; width: 11; height: 11; radius: 5.5
                        color: "transparent"
                        border.width: 1.6
                        border.color: Qt.rgba(1, 1, 1, 0.65)
                    }
                    Rectangle {
                        x: 9.5; y: 11.5; width: 6; height: 1.8; radius: 0.9
                        rotation: 45
                        antialiasing: true
                        color: Qt.rgba(1, 1, 1, 0.65)
                    }
                }

                TextInput {
                    id: input
                    anchors { fill: parent; leftMargin: 37; rightMargin: 15 }
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    focus: true
                    color: Qt.rgba(1, 1, 1, 0.90)
                    selectionColor: "#1db954"
                    selectedTextColor: "#ffffff"
                    font.family: "Inter"
                    font.pixelSize: 13
                    cursorDelegate: Rectangle {
                        id: caret
                        width: 1
                        color: "#ffffff"
                        visible: input.cursorVisible
                        Behavior on x { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
                    }
                    onTextEdited: {
                        glowAnim.restart();
                        wiggle.restart();
                        if (win.results.length === 0) shakeAnim.restart();
                    }

                    Keys.onEscapePressed: win.close()
                    Keys.onReturnPressed: win.activate(win.sel)
                    Keys.onEnterPressed: win.activate(win.sel)
                    Keys.onUpPressed: win.move(-1, false)
                    Keys.onDownPressed: win.move(1, false)
                    Keys.onTabPressed: win.move(1, true)
                    Keys.onBacktabPressed: win.move(-1, true)

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: input.text === "" && input.preeditText === ""
                        text: "Buscar"
                        color: Qt.rgba(1, 1, 1, 0.45)
                        font: input.font
                    }
                }
            }

            Text {
                anchors { top: field.bottom; topMargin: 6; horizontalCenter: parent.horizontalCenter }
                height: 61
                verticalAlignment: Text.AlignVCenter
                text: "Sin resultados"
                color: Qt.rgba(1, 1, 1, 0.55)
                font.family: "Inter"
                font.pixelSize: 13
                opacity: win.results.length === 0 ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 220 } }
            }

            ListView {
                id: list
                x: 7
                anchors { top: field.bottom; topMargin: 6; bottom: parent.bottom; bottomMargin: 7 }
                width: parent.width - 14
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: ScriptModel { values: win.results }

                add: Transition {
                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 220 }
                    NumberAnimation { property: "scale"; from: 0.86; to: 1; duration: 340; easing.type: Easing.OutBack }
                }
                remove: Transition {
                    NumberAnimation { property: "opacity"; to: 0; duration: 130 }
                    NumberAnimation { property: "scale"; to: 0.9; duration: 130 }
                }
                // las que solo se corren: terminan tambien cualquier entrada a medias
                displaced: Transition {
                    NumberAnimation { property: "y"; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
                    NumberAnimation { properties: "opacity,scale"; to: 1; duration: 200 }
                }
                move: Transition {
                    NumberAnimation { property: "y"; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 1.1 }
                    NumberAnimation { properties: "opacity,scale"; to: 1; duration: 200 }
                }

                // #entry:selected — una sola pastilla que viaja con resorte
                Rectangle {
                    id: pill
                    parent: list.contentItem
                    z: -1
                    visible: win.results.length > 0
                    x: 3
                    y: list.originY + win.sel * 61 + 4 + (win.introT < 420 ? 18 * (1 - win.springEase(win.introT / 420)) : 0)
                    width: list.width - 6
                    height: 52
                    radius: 12
                    color: Qt.rgba(1, 1, 1, 0.10)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.18)
                    Behavior on y { enabled: win.introT >= 600; NumberAnimation { duration: 280; easing.type: Easing.OutBack; easing.overshoot: 1.5 } }
                    InsetShine {
                        anchors.fill: parent
                        anchors.margins: 1
                        radius: 11
                        shineTop: Qt.rgba(1, 1, 1, 0.28)
                        shineBottom: Qt.rgba(0, 0, 0, 0.18)
                    }
                }

                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool selected: index === win.sel
                    readonly property bool lit: selected || mouse.containsMouse
                    readonly property real p: Math.max(0, Math.min(1, (win.introT - Math.min(index, 8) * 22) / 420))

                    readonly property Item iconItem: img
                    readonly property string iconSource: {
                        const icon = modelData.icon;
                        return icon.startsWith("/") ? "file://" + icon
                             : Quickshell.iconPath(icon || "application-x-executable", "application-x-executable");
                    }

                    width: ListView.view.width
                    height: 61   // flowboxchild 3 + margen 1 + fila 52 + margen 2 + 3

                    // #entry
                    Rectangle {
                        x: 3 + (1 - enter) * 34
                        y: 4 + (1 - enter) * 18
                        width: parent.width - 6
                        height: 52
                        readonly property real enter: row.p < 1 ? win.springEase(row.p) : 1
                        opacity: Math.min(1, enter * 1.25)
                        scale: mouse.pressed ? 0.96 : 1
                        radius: 12
                        color: mouse.containsMouse && !row.selected ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0)
                        Behavior on color { ColorAnimation { duration: 200 } }
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                        // #img
                        ClippingRectangle {
                            id: img
                            x: row.selected ? 21 : 15
                            scale: row.selected ? 1.14 : 1
                            anchors.verticalCenter: parent.verticalCenter
                            width: 32; height: 32
                            radius: 8
                            color: "transparent"
                            Behavior on x { NumberAnimation { duration: 300; easing.type: Easing.OutBack; easing.overshoot: 2.4 } }
                            Behavior on scale { NumberAnimation { duration: 340; easing.type: Easing.OutBack; easing.overshoot: 3.2 } }

                            Image {
                                anchors.fill: parent
                                sourceSize: Qt.size(32, 32)
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                source: row.iconSource
                            }
                            // [anim 7] el icono se inclina hacia el puntero
                            transform: [
                                Rotation {
                                    origin.x: 16; origin.y: 16
                                    axis { x: 0; y: 1; z: 0 }
                                    angle: mouse.containsMouse ? Math.max(-1, Math.min(1, (mouse.mouseX - 36) / 120)) * 28 : 0
                                    Behavior on angle { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                },
                                Rotation {
                                    origin.x: 16; origin.y: 16
                                    axis { x: 1; y: 0; z: 0 }
                                    angle: mouse.containsMouse ? Math.max(-1, Math.min(1, (30 - mouse.mouseY) / 26)) * 24 : 0
                                    Behavior on angle { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                }
                            ]
                        }
                        // #text
                        Text {
                            anchors { left: img.right; leftMargin: 10; right: parent.right; rightMargin: 15; verticalCenter: parent.verticalCenter }
                            elide: Text.ElideRight
                            textFormat: Text.StyledText   // [anim 3]; highlight() escapa el nombre
                            text: Search.highlight(row.modelData.name, input.text, "#1db954")
                            color: Qt.rgba(1, 1, 1, row.lit ? 1 : 0.88)
                            font.family: "Inter"
                            font.pixelSize: 13
                            Behavior on color { ColorAnimation { duration: 260 } }
                        }
                    }

                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        // selecciona solo si el puntero se movio de verdad (no si la lista
                        // se desplazo bajo un puntero quieto)
                        onPositionChanged: m => {
                            const at = mapToItem(null, m.x, m.y);
                            const last = win.lastMouse;
                            win.lastMouse = at;
                            if (last.x >= 0 && (Math.abs(at.x - last.x) > 0.5 || Math.abs(at.y - last.y) > 0.5))
                                win.sel = row.index;
                        }
                        onClicked: win.activate(row.index)
                    }
                }
            }
        }
        }
    }

    PanelWindow {
        id: dest
        property real shown: 0
        property bool moving: false
        screen: win.screen
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        mask: Region {}
        WlrLayershell.namespace: "qs-buscador-destino"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Rectangle {
            id: ghost
            opacity: dest.shown
            radius: 12
            color: Qt.rgba(10/255, 10/255, 16/255, 0.35)
            border.width: 2
            border.color: "#1db954"
            Behavior on x { enabled: dest.moving; NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }
            Behavior on y { enabled: dest.moving; NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }
            Behavior on width { enabled: dest.moving; NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }
            Behavior on height { enabled: dest.moving; NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }
        }
        Image {
            id: flyer
            opacity: dest.shown
            width: 32; height: 32
            sourceSize: Qt.size(128, 128)
            fillMode: Image.PreserveAspectFit
            Behavior on x { enabled: dest.moving; NumberAnimation { duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
            Behavior on y { enabled: dest.moving; NumberAnimation { duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
            Behavior on scale { enabled: dest.moving; NumberAnimation { duration: 380; easing.type: Easing.OutBack; easing.overshoot: 2 } }
        }
    }
}
