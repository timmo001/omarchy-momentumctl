import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  property var shell: null
  property var service: null
  property bool opened: false
  readonly property color foreground: Commons.Color.foreground
  readonly property string fontFamily: Style.font.family
  readonly property PanelLook look: PanelLook { foreground: root.foreground }
  readonly property color mutedColor: look.muted
  readonly property bool soundVisible: sectionRows("Sound").length > 0
  readonly property bool behaviourVisible: sectionRows("Behaviour").length > 0
  readonly property bool connected: service !== null && service.connected
  readonly property bool controllable: connected && !service.busy
  readonly property var antiWindModes: ["off", "auto", "max"]
  readonly property var autoPowerOffChoices: ["never", "15", "30", "60"]
  readonly property var eqPresets: ["neutral", "rock", "pop", "dance", "hip-hop", "classical", "movie", "jazz", "harman"]
  readonly property var transparencyModes: ["off", "adaptive", "custom"]
  readonly property string transparencyMode: connected ? service.transparencyMode : ""
  readonly property var soundModes: ["eq", "speech"]
  // Smart Control greys out the EQ and bass boost under Speech Clarity, though
  // the headset still answers them.
  readonly property bool speechClarity: connected && service.soundMode === "speech"
  readonly property int transparencyStep: 10
  // Shared live value so the custom button, slider, and keyboard steps agree
  // while a transparency change is still waiting to be sent.
  property int transparencyLive: 0
  // Band gains as shown, ahead of the headset while a change waits to be sent.
  property var eqLive: []
  readonly property var eqBandLabels: ["63 Hz", "250 Hz", "1 kHz", "4 kHz", "8 kHz"]
  readonly property real eqGainStep: 0.5
  readonly property real eqGainLimit: 12
  readonly property string cursorKey: filterController.selectedEntry() ? filterController.selectedEntry().key : ""
  readonly property string cursorRowKey: filterController.selectedEntry() ? filterController.selectedEntry().rowKey : ""
  readonly property var panelBar: QtObject {
    readonly property color foreground: root.foreground
    readonly property color background: Commons.Color.background
    readonly property color urgent: Commons.Color.urgent
    readonly property string fontFamily: root.fontFamily
  }

  // Transparency covers the whole noise control state: off, adaptive, or a
  // custom level. Anti-wind has nothing to act on with noise control off.
  readonly property var rows: [
    { key: "transparency", kind: "transparency", choices: transparencyModes, property: "transparencyMode", icon: 0xf07c5, primaryText: strings.t("row.transparency"), secondaryText: "transparency off adaptive custom noise", section: "Noise control" }
  ].concat(transparencyMode !== "off" ? [
    { key: "anti-wind", kind: "choice", choices: antiWindModes, property: "antiWind", icon: 0xf059d, primaryText: strings.t("row.antiWind"), secondaryText: "anti wind off auto max", section: "Noise control" }
  ] : []).concat(service && service.soundMode !== null ? [
    { key: "sound-mode", kind: "choice", choices: soundModes, property: "soundMode", icon: 0xf075a, primaryText: strings.t("row.soundMode"), secondaryText: "sound mode graphic eq speech clarity", section: "Sound" }
  ] : []).concat(service && service.bassBoost !== null ? [
    toggleRow("bass-boost", "bassBoost", 0xf0f6f, strings.t("row.bassBoost"), "Sound")
  ] : []).concat(service && service.eqPreset !== null ? [
    { key: "eq-preset", kind: "preset", choices: eqPresets, property: "eqPreset", icon: 0xf0ea2, primaryText: strings.t("row.equaliser"), secondaryText: "equaliser eq preset " + eqPresets.join(" "), section: "Sound" }
  ] : []).concat(service && service.codecs.length > 0 ? [
    { key: "codec", kind: "choice", choices: service.codecs, property: "codec", icon: 0xf00b0, primaryText: strings.t("row.codec"), secondaryText: "bluetooth codec " + service.codecs.join(" "), section: "Sound" }
  ] : []).concat([
    toggleRow("smart-pause", "smartPause", 0xf03e6, strings.t("row.smartPause"), "Behaviour"),
    toggleRow("on-head-detection", "onHeadDetection", 0xf133b, strings.t("row.onHeadDetection"), "Behaviour"),
    toggleRow("auto-answer", "autoAnswer", 0xf03f6, strings.t("row.autoAnswer"), "Behaviour"),
    toggleRow("comfort-call", "comfortCall", 0xf05cb, strings.t("row.comfortCall"), "Behaviour")
  ]).concat(service && service.callProfileSwitch !== null ? [
    toggleRow("call-profile-switch", "callProfileSwitch", 0xf02ce, strings.t("row.callProfileSwitch"), "Behaviour")
  ] : []).concat(service && service.touchControls !== null ? [
    toggleRow("touch-controls", "touchControls", 0xf0741, strings.t("row.touchControls"), "Behaviour")
  ] : []).concat(service && service.autoPowerOff !== null ? [
    { key: "auto-power-off", kind: "choice", choices: autoPowerOffChoices, property: "autoPowerOff", icon: 0xf0904, primaryText: strings.t("row.autoPowerOff"), secondaryText: "auto power off never 15 30 60 minutes", section: "Behaviour" }
  ] : [])

  function toggleRow(key, property, icon, label, section) {
    // The key doubles as English search terms, so a translated panel still finds "comfort call".
    return { key: key, kind: "toggle", property: property, icon: icon, primaryText: label, secondaryText: key.split("-").join(" "), section: section }
  }

  function rowEnabled(entry) {
    return !(speechClarity && (entry.key === "bass-boost" || entry.key === "eq-preset"))
  }

  // Every clickable control is its own cursor stop, so Up and Down walk the
  // buttons inside a row as well as the rows themselves. Disabled rows have
  // none.
  function buildNavigationEntries(entries) {
    var targets = [{ key: "action:refresh", rowKey: "action:refresh", kind: "refresh", navigation: true }]
    for (var i = 0; i < entries.length; i++) {
      var entry = entries[i]
      if (!rowEnabled(entry)) continue
      if (entry.kind === "toggle")
        targets.push({ key: entry.key, rowKey: entry.key, row: entry, kind: "toggle" })
      else if (entry.kind === "preset") {
        targets.push({ key: entry.key + ":previous", rowKey: entry.key, row: entry, kind: "cycle", delta: -1 })
        targets.push({ key: entry.key + ":next", rowKey: entry.key, row: entry, kind: "cycle", delta: 1 })
        for (var band = 0; band < eqBandLabels.length; band++)
          targets.push({ key: "eq-band:" + band, rowKey: entry.key, row: entry, kind: "band", band: band })
      }
      else if (entry.kind === "choice" || entry.kind === "transparency") {
        for (var choice = 0; choice < entry.choices.length; choice++)
          targets.push({ key: entry.key + ":" + entry.choices[choice], rowKey: entry.key, row: entry, kind: "choice", value: entry.choices[choice] })
        if (entry.kind === "transparency" && transparencyMode === "custom") {
          targets.push({ key: entry.key + ":decrement", rowKey: entry.key, row: entry, kind: "step", delta: -1 })
          targets.push({ key: entry.key + ":increment", rowKey: entry.key, row: entry, kind: "step", delta: 1 })
        }
      }
    }
    return targets
  }

  function sectionRows(section) {
    return filterController.filteredModel.filter(function(entry) { return entry.section === section })
  }

  function select(key) {
    filterController.selectIndex(filterController.indexForKey(key))
  }

  function targetSelected(key) {
    return cursorKey === key
  }

  function onOff(value) {
    return value ? strings.t("value.on") : strings.t("value.off")
  }

  function choiceLabel(value) {
    if (/^\d+$/.test(value)) return strings.t("value.minutes").arg(value)
    var capitalised = value.split("-").map(function(part) { return part.charAt(0).toUpperCase() + part.slice(1) }).join("-")
    // Modes ("off", "eq", ...) and EQ presets have their own keys; an unknown value keeps its own name.
    return strings.t("choice." + value, strings.t("preset." + value, capitalised))
  }

  // Codec names come from PipeWire already in their usual case.
  function optionLabel(entry, value) {
    return entry.key === "codec" ? value : choiceLabel(value)
  }

  function eqGainLabel(gain) {
    return (gain > 0 ? "+" : "") + gain + " dB"
  }

  function rowValue(entry) {
    if (!connected) return strings.t("value.unavailable")
    if (!rowEnabled(entry)) return strings.t("value.speechClarityOnly")
    if (entry.kind === "toggle") return onOff(service[entry.property])
    if (entry.kind === "preset") return strings.t("value.storedOnHeadset")
    if (entry.kind === "transparency") {
      if (transparencyMode === "adaptive") return strings.t("value.adaptiveLevel").arg(service.transparency)
      if (transparencyMode === "custom") return strings.t("value.percent").arg(Math.round(transparencyLive))
    }
    if (entry.key === "codec") return service.codec || strings.t("value.unknown")
    return choiceLabel(service[entry.property])
  }

  function rowActive(entry) {
    if (!connected) return false
    if (entry.kind === "toggle") return service[entry.property]
    if (entry.kind === "preset") return service.eqPreset !== "neutral"
    return service[entry.property] !== "off" && service[entry.property] !== "never"
  }

  function toggle(entry) {
    if (controllable && rowEnabled(entry)) service.setValue(entry.key, service[entry.property] ? "off" : "on")
  }

  function setChoice(entry, value) {
    if (!controllable || service[entry.property] === value) return
    if (entry.kind === "transparency") service.setTransparencyMode(value)
    else service.setValue(entry.key, value)
  }

  function stepChoice(entry, delta) {
    if (!controllable) return
    var index = entry.choices.indexOf(service[entry.property])
    setChoice(entry, entry.choices[Math.max(0, Math.min(entry.choices.length - 1, index + delta))])
  }

  // Presets wrap around. A custom curve starts from the first or last one.
  function cyclePreset(entry, delta) {
    if (!controllable || speechClarity) return
    var index = entry.choices.indexOf(service[entry.property])
    var next = index < 0 ? (delta > 0 ? 0 : entry.choices.length - 1)
      : (index + delta + entry.choices.length) % entry.choices.length
    eqDebounce.stop()
    if (service.eq) eqLive = service.eq.slice()
    service.setValue(entry.key, entry.choices[next])
  }

  function setEqBand(band, gain) {
    if (!controllable || speechClarity || band >= eqLive.length) return
    var snapped = Math.round(Math.max(-eqGainLimit, Math.min(eqGainLimit, gain)) / eqGainStep) * eqGainStep
    if (snapped === eqLive[band]) return
    var next = eqLive.slice()
    next[band] = snapped
    eqLive = next
    eqDebounce.restart()
  }

  function stepEqBand(band, delta) {
    if (band < eqLive.length) setEqBand(band, eqLive[band] + delta * eqGainStep)
  }

  // Sends only the bands that differ from the headset, once it's free.
  function sendEq() {
    if (!service || !service.eq) return
    if (service.busy) {
      eqDebounce.restart()
      return
    }
    var commands = []
    for (var band = 0; band < eqLive.length; band++)
      if (eqLive[band] !== service.eq[band]) commands.push(["eq-band", band, eqLive[band]])
    service.setValues(commands)
  }

  function stepTransparency(delta) {
    if (!controllable || transparencyMode !== "custom") return
    var current = transparencyDebounce.running ? transparencyDebounce.value : transparencyLive
    var next = Math.max(0, Math.min(100, current + delta * transparencyStep))
    if (next === current) return
    setTransparency(next)
  }

  function setTransparency(value) {
    transparencyLive = value
    transparencyDebounce.value = value
    transparencyDebounce.restart()
  }

  function activateEntry(entry) {
    if (!entry) return
    if (entry.kind === "refresh") { if (service) service.refresh() }
    else if (entry.kind === "toggle") toggle(entry.row)
    else if (entry.kind === "step") stepTransparency(entry.delta)
    else if (entry.kind === "choice") setChoice(entry.row, entry.value)
    else if (entry.kind === "cycle") cyclePreset(entry.row, entry.delta)
    else if (entry.kind === "band") setEqBand(entry.band, 0)
  }

  function adjust(direction) {
    var entry = filterController.selectedEntry()
    if (!entry || !entry.row) return false
    if (entry.kind === "step") stepTransparency(direction)
    else if (entry.kind === "choice") stepChoice(entry.row, direction)
    else if (entry.kind === "cycle") cyclePreset(entry.row, direction)
    else if (entry.kind === "band") stepEqBand(entry.band, direction)
    else return false
    return true
  }

  function batteryIcon(level) {
    if (level >= 95) return String.fromCodePoint(0xf0079)
    return String.fromCodePoint(0xf007a + Math.max(0, Math.min(8, Math.floor(level / 10) - 1)))
  }

  function heroMeta() {
    if (connected) return [
      service.firmware ? strings.t("panel.firmware").arg(service.firmware) : "",
      service.codec,
      service.sampleRate > 0 ? (service.sampleRate / 1000) + " kHz" : ""
    ].filter(function(part) { return part !== "" }).join(" • ")
    if (service && service.error) return service.error
    return strings.t("panel.waiting")
  }

  function scrollCursorIntoView() {
    var item = null
    if (cursorRowKey === "action:refresh") item = noiseHeading
    else {
      var repeaters = [noiseRepeater, soundRepeater, behaviourRepeater]
      for (var r = 0; r < repeaters.length && !item; r++)
        for (var i = 0; i < repeaters[r].count; i++)
          if (repeaters[r].itemAt(i) && repeaters[r].itemAt(i).rowKey === cursorRowKey) item = repeaters[r].itemAt(i)
    }
    if (!item) return
    var point = item.mapToItem(contentColumn, 0, 0)
    if (point.y < scrollArea.contentY) scrollArea.contentY = point.y
    else if (point.y + item.height > scrollArea.contentY + scrollArea.height)
      scrollArea.contentY = point.y + item.height - scrollArea.height
  }

  function open(payloadJson) {
    opened = true
    filterController.reset()
    if (service) {
      transparencyLive = service.customTransparency
      eqLive = service.eq ? service.eq.slice() : []
      service.refresh()
    }
    Qt.callLater(function() {
      scrollArea.contentY = 0
      filterController.forceActiveFocus()
    })
  }
  function close() {
    opened = false
  }
  function requestClose() {
    if (shell && typeof shell.hide === "function") shell.hide("timmo.momentumctl")
    else close()
  }

  component ControlButton: BorderSurface {
    id: controlButton
    required property var panel
    property string label: ""
    property string targetKey: ""
    property bool selected: false
    property bool available: true
    readonly property bool actionable: targetKey !== "" && available && panel.controllable
    readonly property bool hot: actionable && (buttonMouse.containsMouse || panel.targetSelected(targetKey))
    signal clicked()

    width: Math.max(Style.space(28), buttonLabel.implicitWidth + Style.space(12))
    height: Style.space(24)
    radius: root.look.controlRadiusFor(height)
    color: hot ? root.look.hover : (selected ? root.look.selectedFill : "transparent")
    borderSpec: hot ? Border.controlSpec("hover-cursor", panel.foreground, panel.foreground) : Border.none()

    Text {
      id: buttonLabel
      anchors.centerIn: parent
      text: controlButton.label
      color: controlButton.panel.foreground
      opacity: controlButton.panel.connected ? 1 : 0.5
      font.family: controlButton.panel.fontFamily
      font.pixelSize: Style.font.body
      font.bold: controlButton.selected
    }

    MouseArea {
      id: buttonMouse
      anchors.fill: parent
      hoverEnabled: true
      enabled: controlButton.targetKey !== ""
      cursorShape: controlButton.actionable ? Qt.PointingHandCursor : Qt.ArrowCursor
      onEntered: controlButton.panel.select(controlButton.targetKey)
      onClicked: if (controlButton.actionable) controlButton.clicked()
    }
  }

  component ControlGroup: BorderSurface {
    id: controlGroup
    required property var panel
    default property alias content: groupRow.data
    implicitWidth: groupRow.implicitWidth + Style.space(4)
    implicitHeight: groupRow.implicitHeight + Style.space(4)
    radius: root.look.controlRadiusFor(height)
    color: "transparent"
    borderSpec: Border.flat(root.look.quietBorder, 1)

    Row {
      id: groupRow
      anchors.centerIn: parent
      spacing: Style.space(2)
    }
  }

  component ControlRow: Item {
    id: controlRow
    required property var panel
    required property var modelData
    required property int index
    readonly property string rowKey: modelData.key
    readonly property bool isToggle: modelData.kind === "toggle"
    readonly property bool isPreset: modelData.kind === "preset"
    readonly property bool usable: panel.rowEnabled(modelData)
    readonly property bool hasCursor: isToggle && panel.targetSelected(rowKey)
    // Set by the PanelCard
    property real indent: 0

    width: parent ? parent.width : 0
    implicitHeight: Math.max(root.look.controlHeight + Style.space(8), rowContent.implicitHeight + Style.space(16))

    CursorSurface {
      id: surface
      x: controlRow.indent
      width: controlRow.width - controlRow.indent * 2
      height: controlRow.height
      radius: root.look.rowRadius
      hasCursor: controlRow.hasCursor
      foreground: controlRow.panel.foreground
      accent: controlRow.panel.foreground
    }

    Rectangle {
      visible: controlRow.index > 0 && !controlRow.hasCursor
      anchors.top: surface.top
      anchors.left: surface.left
      anchors.right: surface.right
      height: 1
      color: root.look.line
    }

    MouseArea {
      anchors.fill: surface
      hoverEnabled: true
      enabled: controlRow.isToggle && controlRow.usable
      cursorShape: controlRow.panel.controllable ? Qt.PointingHandCursor : Qt.ArrowCursor
      onEntered: controlRow.panel.select(controlRow.rowKey)
      onClicked: controlRow.panel.toggle(controlRow.modelData)
    }

    Column {
      id: rowContent
      anchors.left: surface.left
      anchors.right: surface.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(8)
      anchors.rightMargin: Style.space(8)
      spacing: Style.space(6)
      opacity: controlRow.usable ? 1 : 0.5

      Row {
        width: parent.width
        spacing: Style.space(10)

        Text {
          width: Style.space(22)
          anchors.verticalCenter: parent.verticalCenter
          text: String.fromCodePoint(controlRow.modelData.icon)
          color: controlRow.panel.foreground
          opacity: controlRow.panel.rowActive(controlRow.modelData) ? 1 : 0.45
          font.family: controlRow.panel.fontFamily
          font.pixelSize: Style.font.icon
          horizontalAlignment: Text.AlignHCenter
        }

        Column {
          width: Math.max(0, parent.width - Style.space(32) - trailing.width - parent.spacing)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)

          Text {
            width: parent.width
            text: controlRow.modelData.primaryText
            textFormat: Text.PlainText
            color: controlRow.panel.foreground
            font.family: controlRow.panel.fontFamily
            font.pixelSize: Style.font.body
            elide: Text.ElideRight
          }

          Text {
            width: parent.width
            text: controlRow.panel.rowValue(controlRow.modelData)
            textFormat: Text.PlainText
            color: controlRow.panel.mutedColor
            font.family: controlRow.panel.fontFamily
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
          }
        }

        Item {
          id: trailing
          readonly property Item control: controlRow.isToggle ? toggleSwitch : (controlRow.isPreset ? presetStepper : modes)
          anchors.verticalCenter: parent.verticalCenter
          width: control.implicitWidth
          height: control.implicitHeight

          ToggleSwitch {
            id: toggleSwitch
            rounded: true
            visible: controlRow.isToggle
            checked: controlRow.panel.rowActive(controlRow.modelData)
            interactive: false
            busy: controlRow.panel.service !== null && controlRow.panel.service.busy
            opacity: controlRow.panel.connected ? 1 : 0.5
            foreground: controlRow.panel.foreground
          }

          PanelSegmented {
            id: modes
            visible: !controlRow.isToggle && !controlRow.isPreset
            look: root.look
            foreground: controlRow.panel.foreground
            fontFamily: controlRow.panel.fontFamily
            opacity: controlRow.panel.connected ? 1 : 0.5
            options: controlRow.isToggle || controlRow.isPreset ? [] : controlRow.modelData.choices.map(function(choice) {
              return { value: choice, label: controlRow.panel.optionLabel(controlRow.modelData, choice) }
            })
            value: controlRow.panel.connected && !controlRow.isToggle && !controlRow.isPreset ? String(controlRow.panel.service[controlRow.modelData.property]) : ""
            cursorValue: {
              var prefix = controlRow.rowKey + ":"
              return controlRow.panel.cursorKey.indexOf(prefix) === 0 ? controlRow.panel.cursorKey.substring(prefix.length) : ""
            }
            onPicked: function(choice) { if (controlRow.panel.controllable) controlRow.panel.setChoice(controlRow.modelData, choice) }
            onOptionHovered: function(choice) { controlRow.panel.select(controlRow.rowKey + ":" + choice) }
          }

          ControlGroup {
            id: presetStepper
            visible: controlRow.isPreset
            panel: controlRow.panel

            ControlButton {
              panel: controlRow.panel
              label: "‹"
              available: controlRow.usable
              targetKey: controlRow.isPreset ? controlRow.rowKey + ":previous" : ""
              onClicked: controlRow.panel.cyclePreset(controlRow.modelData, -1)
            }
            ControlButton {
              panel: controlRow.panel
              label: controlRow.isPreset && controlRow.panel.connected ? controlRow.panel.choiceLabel(controlRow.panel.service.eqPreset) : ""
            }
            ControlButton {
              panel: controlRow.panel
              label: "›"
              available: controlRow.usable
              targetKey: controlRow.isPreset ? controlRow.rowKey + ":next" : ""
              onClicked: controlRow.panel.cyclePreset(controlRow.modelData, 1)
            }
          }
        }
      }

      // The level only applies in custom mode, so the slider and stepper stay
      // disabled for off and adaptive.
      Row {
        id: levelRow
        visible: controlRow.modelData.kind === "transparency"
        readonly property bool custom: controlRow.panel.transparencyMode === "custom"
        x: Style.space(32)
        width: parent.width - Style.space(32)
        spacing: Style.space(10)

        PanelSlider {
          anchors.verticalCenter: parent.verticalCenter
          width: Math.max(0, parent.width - stepper.implicitWidth - parent.spacing)
          bar: controlRow.panel.panelBar
          minimum: 0
          maximum: 100
          step: 5
          value: controlRow.panel.transparencyLive
          enabled: controlRow.panel.controllable && levelRow.custom
          opacity: enabled ? 1 : 0.5
          onMoved: function(value) {
            controlRow.panel.select("transparency:decrement")
            controlRow.panel.setTransparency(Math.round(value))
          }

          // PanelSlider steps on any wheel event, including a touchpad's
          // stray ones while the pointer rests on it, so the level only
          // changes by dragging, clicking or the keyboard.
          MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: function(wheel) { wheel.accepted = true }
          }
        }

        ControlGroup {
          id: stepper
          anchors.verticalCenter: parent.verticalCenter
          panel: controlRow.panel
          opacity: levelRow.custom ? 1 : 0.5

          ControlButton {
            panel: controlRow.panel
            label: "−"
            targetKey: levelRow.custom ? "transparency:decrement" : ""
            onClicked: controlRow.panel.stepTransparency(-1)
          }
          ControlButton {
            panel: controlRow.panel
            label: Math.round(controlRow.panel.transparencyLive) + "%"
          }
          ControlButton {
            panel: controlRow.panel
            label: "+"
            targetKey: levelRow.custom ? "transparency:increment" : ""
            onClicked: controlRow.panel.stepTransparency(1)
          }
        }
      }

      // One slider per band. The value button resets its band to 0 dB.
      Repeater {
        model: controlRow.isPreset ? controlRow.panel.eqLive.length : 0

        Row {
          id: bandRow
          required property int index
          x: Style.space(32)
          width: parent.width - Style.space(32)
          spacing: Style.space(10)

          Text {
            width: Style.space(48)
            anchors.verticalCenter: parent.verticalCenter
            text: controlRow.panel.eqBandLabels[bandRow.index]
            color: controlRow.panel.mutedColor
            font.family: controlRow.panel.fontFamily
            font.pixelSize: Style.font.caption
          }

          PanelSlider {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, parent.width - Style.space(48) - bandValue.width - parent.spacing * 2)
            bar: controlRow.panel.panelBar
            minimum: -controlRow.panel.eqGainLimit
            maximum: controlRow.panel.eqGainLimit
            step: controlRow.panel.eqGainStep
            value: controlRow.panel.eqLive[bandRow.index]
            enabled: controlRow.panel.controllable && controlRow.usable
            opacity: enabled || !controlRow.usable ? 1 : 0.5
            onMoved: function(value) {
              controlRow.panel.select("eq-band:" + bandRow.index)
              controlRow.panel.setEqBand(bandRow.index, value)
            }

            // Scrolling over the stacked sliders would nudge the bands, so
            // they only change by dragging, clicking or the keyboard.
            MouseArea {
              anchors.fill: parent
              acceptedButtons: Qt.NoButton
              onWheel: function(wheel) { wheel.accepted = true }
            }
          }

          ControlButton {
            id: bandValue
            width: Style.space(64)
            anchors.verticalCenter: parent.verticalCenter
            panel: controlRow.panel
            label: controlRow.panel.eqGainLabel(controlRow.panel.eqLive[bandRow.index])
            available: controlRow.usable
            targetKey: "eq-band:" + bandRow.index
            onClicked: controlRow.panel.setEqBand(bandRow.index, 0)
          }
        }
      }
    }
  }

  Connections {
    target: root.service
    function onCustomTransparencyChanged() {
      if (!transparencyDebounce.running) root.transparencyLive = root.service.customTransparency
    }
    function onEqChanged() {
      if (!eqDebounce.running) root.eqLive = root.service.eq ? root.service.eq.slice() : []
    }
  }

  PanelWindow {
    visible: root.opened
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "timmo-momentumctl"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    Rectangle {
      anchors.fill: parent
      color: Commons.Color.menu.scrim
      MouseArea {
        anchors.fill: parent
        onClicked: root.requestClose()
      }
    }

    Rectangle {
      anchors.centerIn: parent
      width: Math.min(Style.space(430), parent.width - Style.space(32))
      height: Math.min(contentColumn.implicitHeight + Style.space(32), Style.space(670), parent.height - Style.space(32))
      color: Commons.Color.background
      radius: Style.space(8)

      MouseArea { anchors.fill: parent; onClicked: {} }

      // FilterablePanel leaves Left and Right unhandled, so they reach this
      // item and adjust the transparency or choice row under the cursor.
      Item {
        anchors.fill: parent
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Left || event.key === Qt.Key_Right)
            event.accepted = root.adjust(event.key === Qt.Key_Left ? -1 : 1)
        }

        FilterablePanel {
          id: filterController
          anchors.fill: parent
          model: root.rows
          navigationModel: root.buildNavigationEntries(filteredModel)
          onActivateRequested: function(entry) { root.activateEntry(entry) }
          onCloseRequested: root.requestClose()
          onRefreshRequested: if (root.service) root.service.refresh()
          onRevealRequested: Qt.callLater(root.scrollCursorIntoView)

          PanelFlickable {
            id: scrollArea
            anchors.fill: parent
            anchors.margins: Style.space(16)
            contentWidth: width
            contentHeight: contentColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            interactive: contentHeight > height
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            Column {
              id: contentColumn
              width: scrollArea.width
              spacing: Style.space(12)

              PanelHeader {
                look: root.look
                title: filterController.filterText || strings.t("panel.title")
                meta: root.heroMeta()
                foreground: root.foreground
                fontFamily: root.fontFamily
                iconOpacity: root.connected ? 1 : 0.5
                iconComponent: Component {
                  Text {
                    text: String.fromCodePoint(root.connected ? 0xf02cb : 0xf07ce)
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.title
                  }
                }
                trailingControl: Component {
                  Row {
                    visible: root.connected && root.service.battery >= 0
                    spacing: Style.space(4)
                    Text {
                      anchors.verticalCenter: parent.verticalCenter
                      text: root.batteryIcon(root.service ? root.service.battery : 0)
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.icon
                    }
                    Text {
                      anchors.verticalCenter: parent.verticalCenter
                      text: (root.service ? root.service.battery : 0) + "%"
                      color: root.mutedColor
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                    }
                  }
                }
              }

              PanelCard {
                look: root.look
                foreground: root.foreground

                SectionHeading {
                  id: noiseHeading
                  title: strings.t("section.noise")
                  refreshLabel: strings.t("section.refresh").arg(title.toLowerCase())
                  refreshingLabel: strings.t("section.refreshing").arg(title.toLowerCase())
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  refreshable: true
                  refreshing: root.service !== null && root.service.busy
                  hasCursor: root.targetSelected("action:refresh")
                  onRefreshHovered: root.select("action:refresh")
                  onRefreshRequested: if (root.service) root.service.refresh()
                }

                Repeater {
                  id: noiseRepeater
                  model: root.sectionRows("Noise control")
                  ControlRow { panel: root }
                }
              }

              PanelCard {
                visible: root.soundVisible
                look: root.look
                foreground: root.foreground

                SectionHeading {
                  title: strings.t("section.sound")
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                }

                Repeater {
                  id: soundRepeater
                  model: root.sectionRows("Sound")
                  ControlRow { panel: root }
                }
              }

              PanelCard {
                visible: root.behaviourVisible
                look: root.look
                foreground: root.foreground

                SectionHeading {
                  title: strings.t("section.behaviour")
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                }

                Repeater {
                  id: behaviourRepeater
                  model: root.sectionRows("Behaviour")
                  ControlRow { panel: root }
                }
              }

              EmptyState {
                visible: filterController.filterText !== "" && filterController.count === 0
                look: root.look
                foreground: root.foreground
                fontFamily: root.fontFamily
                fontSize: Style.font.body
                horizontalAlignment: Text.AlignHCenter
                text: strings.t("panel.noMatches").arg(filterController.filterText)
              }
            }
          }
        }
      }
    }
  }

  Timer {
    id: transparencyDebounce
    property int value: 0
    interval: 350
    repeat: false
    onTriggered: if (root.service) root.service.setCustomTransparency(value)
  }

  Timer {
    id: eqDebounce
    interval: 350
    repeat: false
    onTriggered: root.sendEq()
  }
}
