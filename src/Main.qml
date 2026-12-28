import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    visible: true
    title: "Nexus ASCII"
    width: 1160; height: 760; minimumWidth: 870; minimumHeight: 600
    flags: Qt.Window | Qt.FramelessWindowHint
    color: theme.background
    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground
    readonly property var st: backend.state
    readonly property color fg: theme.foreground
    readonly property color dim: Qt.tint(color, Qt.alpha(fg,0.66))
    readonly property color line: Qt.tint(color, Qt.alpha(fg,0.17))
    readonly property color panel: Qt.tint(color, Qt.alpha(fg,0.035))
    readonly property color ink: Qt.tint(theme.accent,Qt.alpha(fg,0.22))
    readonly property color good: theme.light ? "#087456" : "#68dcad"
    readonly property string mono: "JetBrainsMono Nerd Font"
    property int route: 0
    property int modelIndex: 0
    property int levelIndex: Math.max(0,modelInfo.levels.indexOf("low"))
    property string detail: ""
    property string page: ""
    readonly property var modelInfo: st.models[modelIndex] || ({name:"codex", levels:[]})
    readonly property string effort: modelInfo.levels[levelIndex] || ""
    readonly property var selected: st.agents.find(a => a.id === detail) || ({})
    readonly property var modes: [qsTr("ECO"),qsTr("CHECK"),qsTr("TEAM")]
    function num(v) { return v === undefined ? "—" : Number(v).toLocaleString(Qt.locale("ru_RU"),'f',0) }
    function show(p) { page=p; modal.open() }
    function submit() {
        if (draft.text.trim() && st.ready && !st.busy) backend.send(draft.text,route,modelInfo.name,effort)
    }
    function inspect(key) { if(key) {detail=key;show("Агент")} }
    onClosing: close => {
        if (st.busy || draft.text.length) {close.accepted=false;show("Выход")}
    }
    Connections {
        target: backend
        function onAccepted() { draft.clear(); chat.positionViewAtEnd() }
    }
    Shortcut { sequence: "Ctrl+Return"; onActivated: win.submit() }
    Shortcut { sequence: "Ctrl+N"; enabled: !win.st.busy; onActivated: backend.fresh() }
    Shortcut { sequence: "Ctrl+W"; onActivated: win.close() }
    Shortcut { sequence: "Ctrl+Q"; onActivated: win.close() }
    Shortcut { sequence: "F1"; onActivated: win.show("Справка") }
    component Txt: Text {
        font.family: win.mono; font.pixelSize: 14
        color: win.fg; textFormat: Text.PlainText
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    component Btn: Button {
        id: b
        property bool chosen: false
        property color tint: win.ink
        property bool solid: false
        property string hint: ""
        implicitHeight: 34; implicitWidth: label.implicitWidth+20
        leftPadding: 3; rightPadding: 3; topPadding: 0; bottomPadding: 0; topInset: 0; bottomInset: 0; hoverEnabled: true
        opacity: enabled ? 1 : 0.44
        contentItem: Txt {
            id: label
            text: "[ " + b.text + " ]"
            font.pixelSize: 13; font.bold: b.chosen || b.solid
            horizontalAlignment: Text.AlignHCenter
            color: b.solid ? theme.accentForeground : b.chosen || b.hovered ? b.tint : win.fg
        }
        background: Rectangle {
            radius: Math.min(theme.radius,4)
            color: b.solid ? theme.accent : b.down ? win.line : b.hovered || b.chosen ? Qt.alpha(b.tint,0.13) : "transparent"
            border.color: b.activeFocus ? win.ink : "transparent"
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        ToolTip.visible: hovered && hint.length>0
        ToolTip.text: hint; ToolTip.delay: 500
    }
    component Rule: Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }
    component Head: Txt { color: win.dim; font.pixelSize: 12; font.letterSpacing: 1.5; font.bold: true }
    component Body: TextEdit {
        color: win.fg; font.family: win.mono; font.pixelSize: 14
        readOnly: true; selectByMouse: true; wrapMode: TextEdit.Wrap
        textFormat: TextEdit.PlainText; selectionColor: theme.accent
    }
    ColumnLayout {
        anchors.fill: parent; spacing: 0
        RowLayout {
            Layout.fillWidth: true; Layout.margins: 10; spacing: 4
            Txt { text: ">_ NEXUS"; color: win.ink; font.bold: true; font.pixelSize: 18; Layout.leftMargin: 8; Layout.rightMargin: 12 }
            Btn { text: qsTr("+ Chat"); objectName:"fresh"; enabled:!win.st.busy; onClicked: backend.fresh() }
            Btn { text:qsTr("History"); enabled: !win.st.busy && win.st.ready; onClicked:{backend.history();win.show(qsTr("History"))} }
            Btn { text:win.st.cwd.split("/").pop() || "/"; hint:win.st.cwd; Layout.maximumWidth:180; enabled:!win.st.busy; onClicked:{path.text=win.st.cwd;win.show("Папка")} }
            Item { Layout.fillWidth: true }
            Btn { text:win.st.write ? qsTr("Project write") : qsTr("Read only"); chosen:win.st.write; enabled:!win.st.busy && !win.st.thread; hint:qsTr("Pick access before the first message"); onClicked:backend.access(!win.st.write) }
            Txt { text:win.st.ready ? "● online" : "○ offline"; color:win.st.ready? win.good:win.dim; font.pixelSize:12 }
            Btn { text:"?"; objectName:"helpButton"; onClicked:win.show("Справка") }
        }
        Rule {}
        RowLayout {
            Layout.fillWidth:true; Layout.fillHeight:true; spacing:0
            ColumnLayout {
                Layout.fillWidth:true; Layout.fillHeight:true; Layout.minimumWidth:400
                Layout.margins:18; spacing:10
                Item {
                    Layout.fillWidth:true;Layout.fillHeight:true
                    ColumnLayout {
                        visible:!win.st.messages.length && !win.st.busy
                        anchors.centerIn:parent; width: Math.min(480,parent.width-12);spacing:14
                        Txt { text:"╔╗╔ ╔═╗ ╲ ╱ ╦ ╦ ╔═╗\n║║║ ╠╣   ╳  ║ ║ ╚═╗\n╝╚╝ ╚═╝ ╱ ╲ ╚═╝ ╚═╝"; color:win.ink; font.pixelSize:23; font.bold:true; Layout.alignment:Qt.AlignHCenter }
                        Txt { text:qsTr("What are we working on?"); font.pixelSize:21; font.bold:true; Layout.alignment:Qt.AlignHCenter }
                        Txt { text:qsTr("Choose a route on the right or start with one agent."); wrapMode:Text.Wrap; color:win.dim; Layout.fillWidth:true; horizontalAlignment:Text.AlignHCenter; font.pixelSize:13 }
                        RowLayout {
                            Layout.alignment:Qt.AlignHCenter
                            Btn { text:qsTr("Project overview"); onClicked:{draft.text="Кратко опиши структуру проекта и с чего начать. Ничего не меняй.";draft.forceActiveFocus()} }
                            Btn { text:qsTr("Review diff"); onClicked:{draft.text="Проверь локальный git diff. Укажи только существенные проблемы и файлы.";draft.forceActiveFocus()} }
                        }
                    }
                    ListView {
                        id:chat; anchors.fill:parent;clip:true; spacing:18; model:win.st.messages
                        property bool follow:true
                        onMovementEnded:follow=atYEnd
                        onContentHeightChanged:if(follow)Qt.callLater(positionViewAtEnd)
                        ScrollBar.vertical:ScrollBar {}
                        delegate: Column {
                            required property var modelData
                            width:chat.width-14;spacing:6
                            Txt {text:"> "+modelData.name; font.bold:true;color:modelData.name==="MAIN"?win.ink:win.good;font.pixelSize:13}
                            Body {text:modelData.text;width:parent.width}
                        }
                    }
                }
                RowLayout {
                    visible:!!win.st.error;Layout.fillWidth:true
                    Txt { Layout.fillWidth:true; text:win.st.error || "";color:theme.light?"#982323":"#ff9286";wrapMode:Text.Wrap;maximumLineCount:3 }
                    Btn {text:win.st.ready?qsTr("Details"):qsTr("Connect");onClicked:win.st.ready?win.show("Ошибка"):backend.connectServer()}
                }
                Txt {visible:win.st.busy;text:"...  "+(win.st.agents[0]?.action || "Codex работает");color:win.good;Layout.fillWidth:true}
                Rectangle {
                    Layout.fillWidth:true; Layout.preferredHeight:Math.min(180,Math.max(96,draft.contentHeight+34))
                    color:win.panel;border.color:draft.activeFocus?win.ink:win.line;radius:theme.radius
                    Txt { x:12;y:13;text:">";color:win.ink;font.bold:true }
                    ScrollView {
                        anchors.fill:parent;anchors.margins:10;anchors.leftMargin:30
                        TextArea {
                            id:draft;leftPadding:5;topPadding:5;objectName:"draft";focus:true;readOnly:win.st.busy
                            Txt {visible:!draft.text.length; x:5;y:5;text:qsTr("Ask Codex…");color:win.dim}
                            font.family:win.mono;font.pixelSize:15;color:win.fg;wrapMode:TextEdit.Wrap
                            placeholderText:"";placeholderTextColor:win.dim
                            selectByMouse:true;background:null
                            Keys.onReturnPressed: e=>{ if(e.modifiers & Qt.ShiftModifier)e.accepted=false;else win.submit() }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth:true;spacing:2
                    Btn { text:win.modelInfo.name; enabled:win.st.ready&&!win.st.busy; Layout.maximumWidth:190;onClicked:win.show("Модель") }
                    Btn { text:win.effort||"auto"; enabled:win.st.ready&&!win.st.busy;onClicked:win.show("Глубина") }
                    Item { Layout.fillWidth:true }
                    Btn { text:win.st.busy?qsTr("Stop"):qsTr("Send ↵");objectName:"send";solid:true;enabled:win.st.busy||(win.st.ready&&!!draft.text.trim());onClicked:win.st.busy?backend.stop():win.submit() }
                }
            }
            Rectangle { Layout.fillHeight:true;implicitWidth:1;color:win.line }
            Rectangle {
                Layout.preferredWidth: Math.min(410,Math.max(345,win.width*0.34)); Layout.fillHeight:true;color:win.panel
                ColumnLayout {
                    anchors.fill:parent;anchors.margins:16;spacing:11
                    Head {text:qsTr("01 / ROUTE")}
                    RowLayout {
                        spacing:0;Layout.fillWidth:true
                        Repeater {
                            model:win.modes
                            Btn {
                                required property int index
                                required property string modelData
                                objectName:"route"+index; Layout.fillWidth:true;Layout.minimumWidth:0
                                text:modelData;chosen:index===win.route;enabled:!win.st.busy
                                onClicked:win.route=index
                            }
                        }
                    }
                    Txt {text:[qsTr("MAIN  →  answer"),qsTr("MAIN  →  CHECK  →  result"),"MAIN  ┬─ SCOUT   факты\n      └─ CHECK   риски"][win.route];color:win.ink;font.bold:true;Layout.minimumHeight:40}
                    Txt { text:win.route===0?qsTr("One task, no extra routing call."):"План для Codex · "+(win.st.helper || "модель Codex")+" · low";color:win.dim;font.pixelSize:12;Layout.fillWidth:true;wrapMode:Text.Wrap }
                    Rule {}
                    Head {text:qsTr("02 / AGENTS   ")+win.st.agents.length}
                    Txt {visible:!win.st.agents.length;text:qsTr("No active tasks");color:win.dim;font.pixelSize:13}
                    ListView {
                        Layout.fillWidth:true;Layout.preferredHeight:Math.min(160,contentHeight);clip:true;model:win.st.agents
                        ScrollBar.vertical:ScrollBar {}
                        delegate: ItemDelegate {
                            required property var modelData
                            width:ListView.view.width;height:54; padding:4
                            onClicked:win.inspect(modelData.id)
                            contentItem:Column {
                                spacing:4
                                Txt {width:parent.width;text:"[ "+modelData.name+" ]  "+(modelData.status||"…");color:win.good;font.bold:true}
                                Txt {width:parent.width;text:(modelData.model||modelData.id.slice(0,7))+" · "+(modelData.action||modelData.task||"—");color:win.dim;font.pixelSize:12}
                            }
                        }
                    }
                    Rule {}
                    Head {text:qsTr("03 / EVENTS")}
                    Txt {visible:!win.st.events.length;text:qsTr("Waiting for Codex events");color:win.dim;font.pixelSize:13}
                    ListView {
                        Layout.fillHeight:true;Layout.fillWidth:true;model:win.st.events;clip:true
                        ScrollBar.vertical:ScrollBar {}
                        delegate:ItemDelegate {
                            required property var modelData
                            width:ListView.view.width;height:32;padding:0
                            contentItem:Txt {text:modelData.time+"  "+modelData.text;color:win.dim;font.pixelSize:12}
                            onClicked:win.inspect(modelData.id)
                        }
                    }
                    Rule {}
                    Head {text:qsTr("04 / MAIN TOKENS")}
                    Txt {text:win.num(win.st.tokens.totalTokens);font.pixelSize:24;font.bold:true}
                    Txt {text:qsTr("Input ")+win.num(win.st.tokens.inputTokens)+qsTr("  /  output ")+win.num(win.st.tokens.outputTokens);font.pixelSize:13;color:win.dim}
                    Txt {text:qsTr("Cached input  ")+win.num(win.st.tokens.cachedInputTokens);color:win.good;font.pixelSize:13}
                }
            }
        }
    }
    Popup {
        id:modal; objectName:"modal"
        anchors.centerIn:parent; width:Math.min(650,win.width-60);height:Math.min(470,win.height-50)
        modal:true; focus:true; padding:20
        background: Rectangle {color:win.color;border.color:win.ink;radius:theme.radius}
        contentItem: ColumnLayout {
            RowLayout {
                Head {text:"// "+win.page;Layout.fillWidth:true}
                Btn {text:"×";onClicked:modal.close()}
            }
            Rule {}
            TextField {id:path;visible:win.page==="Папка";Layout.fillWidth:true;selectByMouse:true;font.family:win.mono;color:win.fg}
            ListView {
                visible:["Модель","Глубина",qsTr("History")].includes(win.page)
                Layout.fillHeight:true;Layout.fillWidth:true;clip:true
                model:win.page==="Модель"?win.st.models:win.page==="Глубина"?win.modelInfo.levels:win.st.recent
                ScrollBar.vertical: ScrollBar {}
                Txt {visible:parent.count===0;text:qsTr("No chats in this directory");color:win.dim}
                delegate:ItemDelegate {
                    required property var modelData
                    required property int index
                    width:ListView.view.width
                    contentItem:Txt {text:"> "+(modelData.name||modelData.id||modelData)}
                    onClicked:{
                        if(win.page==="Модель"){win.modelIndex=index;win.levelIndex=Math.max(0,win.modelInfo.levels.indexOf("low"))}
                        else if(win.page==="Глубина")win.levelIndex=index
                        else backend.resume(modelData.id)
                        modal.close()
                    }
                }
            }
            ScrollView {
                Layout.fillWidth:true;Layout.fillHeight:true
                visible:!["Модель","Глубина",qsTr("History")].includes(win.page)
                contentWidth:availableWidth
                Body {
                    text:win.page==="Агент" ? [win.selected.name,win.selected.model,win.selected.id,win.selected.status,
                        win.selected.action,win.selected.task,win.selected.result,"Токены: "+win.num(win.selected.tokens)].filter(Boolean).join("\n\n"):
                        win.page==="Папка"?"Укажите полный путь к проекту. Откроется новый чат в режиме чтения.":
                        win.page==="Ошибка"?win.st.error:
                        win.page==="Выход"?"Закрыть приложение? Черновик или выполняемая задача могут быть потеряны.":
                        "ЭКО     Один агент. Дополнительных инструкций нет.\nПРОВЕРКА     MAIN запрашивает независимую проверку.\nКОМАНДА     MAIN поручает сбор фактов и проверку двум помощникам.\n\nНажмите на агента или событие для просмотра задания. Маршрут — запрос к Codex. Фактический запуск отражается в событиях.\n\nДоступ выбирается до начала чата. В режиме записи Codex может менять файлы проекта.\n\nEnter / Ctrl+Enter   отправить\nShift+Enter          новая строка\nCtrl+N               новый чат\nCtrl+W / Ctrl+Q      закрыть\nF1                   справка"
                }
            }
            Btn {visible:win.page==="Папка"||win.page==="Выход";solid:true;text:win.page==="Выход"?qsTr("Quit"):qsTr("Open folder");onClicked:{if(win.page==="Выход")Qt.quit();else backend.folder(path.text);modal.close()}}
        }
    }
    Popup {
        anchors.centerIn:parent;visible:!!win.st.prompt;modal:true;closePolicy:Popup.NoAutoClose
        width:620;height:350;padding:16
        background:Rectangle {color:win.color;border.color:win.ink}
        contentItem:ColumnLayout {
            Head {text:qsTr("PERMISSION REQUEST")}
            ScrollView {Layout.fillHeight:true;Layout.fillWidth:true;contentWidth:availableWidth;Body{text:win.st.prompt||""}}
            RowLayout {
                Btn {text:qsTr("Deny");onClicked:backend.decide(false)}
                Btn {text:qsTr("Allow once");onClicked:backend.decide(true)}
            }
        }
    }
}
