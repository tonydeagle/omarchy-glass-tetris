import QtQuick
import QtMultimedia

Item {
  id: audio

  property real volume: 0.72

  SoundEffect { id: sfxMove;     source: Qt.resolvedUrl("sounds/move.wav");     volume: audio.volume * 0.75 }
  SoundEffect { id: sfxRotate;   source: Qt.resolvedUrl("sounds/rotate.wav");   volume: audio.volume * 0.85 }
  SoundEffect { id: sfxLock;     source: Qt.resolvedUrl("sounds/lock.wav");     volume: audio.volume * 0.80 }
  SoundEffect { id: sfxDrop;     source: Qt.resolvedUrl("sounds/drop.wav");     volume: audio.volume * 0.90 }
  SoundEffect { id: sfxHold;     source: Qt.resolvedUrl("sounds/hold.wav");     volume: audio.volume * 0.85 }
  SoundEffect { id: sfxClear;    source: Qt.resolvedUrl("sounds/clear.wav");    volume: audio.volume * 0.95 }
  SoundEffect { id: sfxTetris;   source: Qt.resolvedUrl("sounds/tetris.wav");   volume: audio.volume }
  SoundEffect { id: sfxLevelUp;  source: Qt.resolvedUrl("sounds/levelup.wav");  volume: audio.volume * 0.92 }
  SoundEffect { id: sfxGameOver; source: Qt.resolvedUrl("sounds/gameover.wav"); volume: audio.volume * 0.90 }

  function play(kind) {
    if (kind === "move") sfxMove.play()
    else if (kind === "rotate") sfxRotate.play()
    else if (kind === "lock") sfxLock.play()
    else if (kind === "drop") sfxDrop.play()
    else if (kind === "hold") sfxHold.play()
    else if (kind === "clear") sfxClear.play()
    else if (kind === "tetris") sfxTetris.play()
    else if (kind === "levelup") sfxLevelUp.play()
    else if (kind === "gameover") sfxGameOver.play()
  }
}
