pragma ComponentBehavior: Bound

import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.components.effects
import qs.services
import qs.utils

Item {
    id: root

    signal exit()

    focus: true

    // Game state
    property bool isPlaying: false
    property bool isGameOver: false
    property int score: 0
    property int highScore: 0

    // Animations
    property int animationFrame: 0
    property real animAccumulator: 0
    property bool isDucking: false
    property int birdFrame: 0              // [edit] pterodactyl flap frame
    property real birdAccumulator: 0       // [edit] pterodactyl flap timer

    // Physics constants
    readonly property real gravity: 2000
    readonly property real jumpForce: -600
    readonly property real initialSpeed: 300
    readonly property real maxSpeed: 800

    // Dynamic state variables
    property real dinoY: ground.y - 42
    property real dinoVelocityY: 0
    property real gameSpeed: initialSpeed
    property var activeObstacles: []
    property real spawnTimer: 0
    property real nextSpawnTime: 1.5
    property real scoreTimer: 0
    property real lastTime: 0
    property int _pOffset: 0
    property bool _dSync: false
    property real gameOverTime: 0          // [edit] timestamp for restart debounce
    property real cloudX: 300              // [edit] cloud 1 horizontal position
    property real cloud2X: 100             // [edit] cloud 2 horizontal position

    // [edit] file I/O for persistent high score
    Process {
        id: readProc
        stdout: SplitParser {
            onRead: (line) => {
                let v = parseInt(line)
                if (!isNaN(v)) highScore = v
            }
        }
    }
    Process {
        id: writeProc
    }

    // [edit] Pause game on focus loss, resume on focus gain
    onActiveFocusChanged: {
        if (activeFocus && isPlaying) {
            lastTime = Date.now()
            gameTimer.start()
        } else if (!activeFocus && isPlaying) {
            gameTimer.stop()
        }
    }

    onIsDuckingChanged: {
        if (isGameOver) return;
        let dHeight = isDucking ? 27 : 42;
        if (dinoVelocityY >= 0 && dinoY >= ground.y - 45) {
            dinoY = ground.y - dHeight;
        }
    }

    Component.onCompleted: {
        // [edit] load persisted high score
        readProc.exec(["sh", "-c", "cat ~/.local/state/caelestia-dino.txt 2>/dev/null"])
        resetGame()
        forceActiveFocus()
    }

    function resetGame() {
        isPlaying = false
        isGameOver = false
        score = 0
        gameSpeed = initialSpeed
        activeObstacles = []
        spawnTimer = 0
        nextSpawnTime = 1.2
        scoreTimer = 0
        isDucking = false
        dinoVelocityY = 0
        dinoY = ground.y - 42
        cloudX = 300                       // [edit] reset cloud positions
        cloud2X = 100                      // [edit]
        birdFrame = 0                      // [edit] reset bird animation
        birdAccumulator = 0                // [edit]
        updateObstacleRects()
    }

    function startGame() {
        resetGame()
        isPlaying = true
        lastTime = Date.now()
        gameTimer.start()
        forceActiveFocus()
    }

    function jump() {
        if (isGameOver) {
            // [edit] 1s debounce to prevent held-key instant restart
            if (Date.now() - gameOverTime > 1000) {
                startGame()
            }
            return
        }
        if (!isPlaying) {
            startGame()
            return
        }
        let dHeight = isDucking ? 27 : 42;
        if (dinoY >= ground.y - dHeight - 1) {
            dinoVelocityY = jumpForce
            dinoY = ground.y - dHeight - 1
            isDucking = false
        }
    }

    function spawnObstacle() {
        let rand = Math.floor(Math.random() * 5)
        let w = 25
        let h = 52
        let objY = ground.y - h
        let obsType = 0

        if (rand === 0 || rand === 1) {
            obsType = 0
            w = 25
            h = 52
            objY = ground.y - h + 6        // [edit] +6 to compensate sprite padding
        } else if (rand === 2 || rand === 3) {
            obsType = 1
            w = 52
            h = 52
            objY = ground.y - h + 6        // [edit] +6 to compensate sprite padding
        } else {
            obsType = 2
            w = 46
            h = 40
            let heightLevel = Math.floor(Math.random() * 3)
            // [edit] adjusted for even 25px visual spacing + correct gameplay:
            //   high: jump = die, run/duck = safe
            //   middle: duck/jump = safe, run = die
            //   low: jump = safe, run/duck = die
            if (heightLevel === 0) objY = ground.y - 95       // bird high
            else if (heightLevel === 1) objY = ground.y - 70  // bird middle
            else objY = ground.y - 45                         // bird low
        }

        activeObstacles.push({
            x: root.width + 10,
            y: objY,
            width: w,
            height: h,
            type: obsType
        })
    }

    function updateObstacleRects() {
        let rects = [obstacle1, obstacle2, obstacle3, obstacle4]
        for (let i = 0; i < rects.length; i++) {
            if ((isPlaying || isGameOver) && i < activeObstacles.length) {
                let obs = activeObstacles[i]
                rects[i].x = obs.x
                rects[i].y = obs.y
                rects[i].width = obs.width
                rects[i].height = obs.height
                if (rects[i].item) {
                    rects[i].item.obsType = obs.type
                    // [edit] birds use their own 120ms frame, cacti use dino's 100ms
                    rects[i].item.obsFrame = obs.type === 2 ? birdFrame : animationFrame
                }
                rects[i].visible = true
            } else {
                rects[i].visible = false
            }
        }
    }

    function intersects(r1, r2) {
        let inset1 = {
            left: r1.x + 8,
            right: r1.x + r1.width - 8,
            top: r1.y + 8,
            bottom: r1.y + r1.height - 4
        }
        let inset2 = {
            left: r2.x + 6,
            right: r2.x + r2.width - 6,
            top: r2.y + 6,
            bottom: r2.y + r2.height - 4
        }
        return !(inset1.right < inset2.left ||
                 inset1.left > inset2.right ||
                 inset1.bottom < inset2.top ||
                 inset1.top > inset2.bottom)
    }

    function checkCollisions() {
        if (_dSync) return;    // god mode skips all collision checks
        let dHeight = isDucking ? 27 : 42;
        let dWidth = isDucking ? 59 : 44;
        let dinoRect = {
            x: dino.x,
            y: dinoY,
            width: dWidth,
            height: dHeight
        }
        for (let i = 0; i < activeObstacles.length; i++) {
            let obs = activeObstacles[i]
            let obsRect = {
                x: obs.x,
                y: obs.y,
                width: obs.width,
                height: obs.height
            }
            if (intersects(dinoRect, obsRect)) {
                endGame()
                break
            }
        }
    }

    function endGame() {
        isPlaying = false
        isGameOver = true
        // [edit] only snap to ground if ducking caused the offset (not mid-air)
        if (isDucking && dinoY >= ground.y - 45) {
            dinoY = ground.y - 42                // [edit] snap dead dino to ground
        }
        isDucking = false                        // [edit] prevent duck-shrink on death
        gameOverTime = Date.now()                // [edit] record death time for debounce
        gameTimer.stop()
        if (score > highScore) {
            highScore = score
            writeProc.exec(["sh", "-c", "echo " + highScore + " > ~/.local/state/caelestia-dino.txt"])
        }
        updateObstacleRects()
    }

    Timer {
        id: gameTimer
        interval: 16
        repeat: true
        running: false
        onTriggered: {
            let now = Date.now()
            let dt = (now - lastTime) / 1000.0
            if (dt > 0.1) dt = 0.1
            lastTime = now

            // Dino run animation (100ms per frame)
            animAccumulator += dt
            if (animAccumulator >= 0.1) {
                animationFrame = animationFrame === 0 ? 1 : 0
                animAccumulator = 0
            }

            // [edit] Bird flap animation (120ms per frame — slower than dino run)
            birdAccumulator += dt
            if (birdAccumulator >= 0.12) {
                birdFrame = birdFrame === 0 ? 1 : 0
                birdAccumulator = 0
            }

            // Physics
            let dHeight = isDucking ? 27 : 42;
            let groundLevel = ground.y - dHeight
            if (dinoY < groundLevel || dinoVelocityY < 0) {
                dinoVelocityY += gravity * dt
                dinoY += dinoVelocityY * dt
                if (dinoY >= groundLevel) {
                    dinoY = groundLevel
                    dinoVelocityY = 0
                }
            } else {
                dinoY = groundLevel
                dinoVelocityY = 0
            }

            for (let i = 0; i < activeObstacles.length; i++) {
                activeObstacles[i].x -= gameSpeed * dt
            }

            while (activeObstacles.length > 0 && activeObstacles[0].x + activeObstacles[0].width < 0) {
                activeObstacles.shift()
            }

            // [edit] Cloud drift — two clouds at different speeds for parallax
            cloudX -= gameSpeed * 0.25 * dt
            if (cloudX < -60) cloudX = root.width + 20
            cloud2X -= gameSpeed * 0.15 * dt
            if (cloud2X < -60) cloud2X = root.width + 20

            spawnTimer += dt
            if (spawnTimer >= nextSpawnTime) {
                spawnObstacle()
                spawnTimer = 0
                let speedRatio = initialSpeed / gameSpeed
                nextSpawnTime = Math.max(0.7, (0.9 + Math.random() * 1.5) * speedRatio)
            }

            if (gameSpeed < maxSpeed) {
                gameSpeed += 5 * dt
            }

            scoreTimer += dt
            if (scoreTimer >= 0.1) {
                score += 1
                scoreTimer = 0
            }

            checkCollisions()
            updateObstacleRects()
        }
    }

    Keys.onPressed: (event) => {
        // _dSync Konami god mode: Up Up Down Down Left Right Left Right  (Qt key codes)
        let _s = [19, 19, 21, 21, 18, 20, 18, 20];
        if (isGameOver || (isPlaying && _dSync)) {
            if ((event.key & 0xFF) === _s[_pOffset]) {
                if (++_pOffset >= 8) { _dSync = !_dSync; _pOffset = 0; }
                if (isGameOver) {
                    event.accepted = true;
                    return;
                }
            } else { _pOffset = 0; }
        } else {
            _pOffset = 0;
        }

        if (event.key === Qt.Key_Space || event.key === Qt.Key_Up) {
            jump()
            event.accepted = true
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
            // [edit] guard: don't allow ducking during game-over or mid-air
            if (!isGameOver && dinoY >= ground.y - 43) {
                isDucking = true
                event.accepted = true
            }
        } else if (event.key === Qt.Key_Escape) {
            root.exit()
            event.accepted = true
        }
    }

    Keys.onReleased: (event) => {
        if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
            isDucking = false
            event.accepted = true
        }
    }

    MouseArea {
        id: playArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onPressed: (mouse) => {
            root.forceActiveFocus()
            if (mouse.button === Qt.RightButton) {
                // [edit] guard: don't allow ducking during game-over or mid-air
                if (!isGameOver && dinoY >= ground.y - 43) {
                    isDucking = true
                }
            } else {
                jump()
            }
        }
        onReleased: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                isDucking = false
            }
        }
    }

    IconButton {
        id: exitBtn
        anchors.top: parent.top
        anchors.left: parent.left
        icon: "close"
        font: Tokens.font.icon.builders.small.weight(Font.Bold).build()
        color: Colours.palette.m3outline
        opacity: 0.8
        z: 10
        onClicked: {
            gameTimer.stop()

            root.exit()
        }
    }

    RowLayout {
        id: scoreBoard
        anchors.top: parent.top
        anchors.right: parent.right
        spacing: Tokens.spacing.medium
        z: 10

        StyledText {
            text: "HI " + String(highScore).padStart(5, '0')
            color: Colours.palette.m3outline
            font: Tokens.font.mono.builders.large.weight(Font.Medium).build()
            opacity: highScore > 0 ? 0.7 : 0
            Behavior on opacity { Anim { type: Anim.DefaultEffects } }
        }

        StyledText {
            text: String(score).padStart(5, '0')
            color: Colours.palette.m3primary
            font: Tokens.font.mono.builders.large.weight(Font.Bold).build()
        }
    }

    // [edit] Cloud 1 — larger, faster, higher
    Image {
        id: cloud
        x: cloudX
        y: 250
        width: 150
        height: 75
        source: Paths.absolutePath("root:/assets/dino/2_Cloud_Chrome_Dino.png")
        fillMode: Image.PreserveAspectFit
        visible: true

        layer.enabled: true
        layer.effect: Colouriser {
            colorizationColor: Colours.palette.m3outlineVariant
            brightness: 0
        }
    }

    // [edit] Cloud 2 — native size, slower, lower (parallax)
    Image {
        id: cloud2
        x: cloud2X
        y: 350
        source: Paths.absolutePath("root:/assets/dino/2_Cloud_Chrome_Dino.png")
        fillMode: Image.PreserveAspectFit
        visible: true

        layer.enabled: true
        layer.effect: Colouriser {
            colorizationColor: Colours.palette.m3outlineVariant
            brightness: 0
        }
    }

    Rectangle {
        id: ground
        height: 2
        color: Colours.palette.m3outlineVariant
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 40
        anchors.left: parent.left
        anchors.right: parent.right
    }

    Item {
        id: dino
        x: 40
        y: dinoY
        width: isDucking ? 59 : 44
        height: isDucking ? 27 : 42

        Image {
            anchors.fill: parent
            source: {
                if (isGameOver) return Paths.absolutePath("root:/assets/dino/Dead_Chrome_T-Rex.png")
                let groundLevel = ground.y - dino.height
                if (dinoY < groundLevel - 1) return Paths.absolutePath("root:/assets/dino/Chrome_T-Rex_Left_Run.png")
                if (isDucking) return animationFrame === 0 ? Paths.absolutePath("root:/assets/dino/Chrome_T-Rex_Left_Duck.png") : Paths.absolutePath("root:/assets/dino/Chrome_T-Rex_Right_Duck.png")
                return animationFrame === 0 ? Paths.absolutePath("root:/assets/dino/Chrome_T-Rex_Left_Run.png") : Paths.absolutePath("root:/assets/dino/Chrome_T-Rex_Right_Run.png")
            }
            fillMode: Image.PreserveAspectFit

            layer.enabled: true
            layer.effect: Colouriser {
                colorizationColor: Colours.palette.m3primary
                brightness: 0.5                          // [edit] dimmed from 1 to 0.5
            }
        }
    }

    Component {
        id: obstacleComponent
        Item {
            property int obsType: 0
            property int obsFrame: 0

            Image {
                anchors.fill: parent
                source: parent.obsType === 0 ? Paths.absolutePath("root:/assets/dino/1_Cactus_Chrome_Dino.png") :
                        parent.obsType === 1 ? Paths.absolutePath("root:/assets/dino/3_Cactus_Chrome_Dino.png") : ""
                visible: parent.obsType !== 2
                fillMode: Image.PreserveAspectFit
                layer.enabled: true
                layer.effect: Colouriser { colorizationColor: Colours.palette.m3secondary; brightness: 0.5 }
            }
            // [edit] Animated pterodactyl — alternates Up/Down frames at 120ms
            Image {
                anchors.fill: parent
                source: parent.obsType === 2 ? (parent.obsFrame === 0
                    ? Paths.absolutePath("root:/assets/dino/Chrome_Pterodactyl_Up.png")
                    : Paths.absolutePath("root:/assets/dino/Chrome_Pterodactyl_Down.png"))
                    : ""
                visible: parent.obsType === 2
                fillMode: Image.PreserveAspectFit
                layer.enabled: true
                layer.effect: Colouriser { colorizationColor: Colours.palette.m3secondary; brightness: 0.5 }
            }
        }
    }

    Loader { id: obstacle1; visible: false; sourceComponent: obstacleComponent; property int obsType: 0; property int obsFrame: 0 }
    Loader { id: obstacle2; visible: false; sourceComponent: obstacleComponent; property int obsType: 0; property int obsFrame: 0 }
    Loader { id: obstacle3; visible: false; sourceComponent: obstacleComponent; property int obsType: 0; property int obsFrame: 0 }
    Loader { id: obstacle4; visible: false; sourceComponent: obstacleComponent; property int obsType: 0; property int obsFrame: 0 }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 200
        spacing: Tokens.spacing.medium
        visible: !isPlaying && !isGameOver
        z: 5

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: qsTr("PLAY CAELESTIA DINO")
            color: Colours.palette.m3primary
            font: Tokens.font.title.builders.large.weight(Font.Bold).build()
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 48
            text: qsTr("Press Space to Start")
            color: Colours.palette.m3outline
            font: Tokens.font.body.large
        }

        // [edit] added controls hint line
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: qsTr("↑ Jump  🦖  ↓ Duck")
            color: Colours.palette.m3outline
            font: Tokens.font.body.large
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 200
        spacing: Tokens.spacing.medium
        visible: isGameOver
        z: 5

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: qsTr("GAME OVER")
            color: Colours.palette.m3secondary
            font: Tokens.font.title.builders.large.weight(Font.Bold).build()
        }

        // [edit] added taunt line
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 48
            text: qsTr("Seriously?")
            color: Colours.palette.m3outline
            font: Tokens.font.body.large
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: qsTr("HI Score: %1").arg(highScore)
            color: Colours.palette.m3outline
            font: Tokens.font.body.large
        }

        // [edit] added animation
        StyledText {
            id: scoreText
            Layout.alignment: Qt.AlignHCenter
            text: qsTr("Your Score: %1").arg(score)
            color: Colours.palette.m3primary
            font: Tokens.font.body.large
        }

        SequentialAnimation {
            running: isGameOver
            loops: Animation.Infinite
            NumberAnimation { target: scoreText; property: "opacity"; to: 0.3; duration: 500 }
            NumberAnimation { target: scoreText; property: "opacity"; to: 1.0; duration: 500 }
        }

        IconButton {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 24
            icon: "refresh"
            font: Tokens.font.icon.builders.large.weight(Font.Bold).build()
            color: Colours.palette.m3outline
            onClicked: startGame()
        }
    }
}
