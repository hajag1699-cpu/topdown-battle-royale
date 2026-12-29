import 'dart:math';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const GameApp());
}

class GameApp extends StatelessWidget {
  const GameApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: GameWidget(
          game: BattleRoyaleGame(),
          overlayBuilderMap: {
            'GameOver': (context, BattleRoyaleGame game) {
              return Center(
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.black87,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.amber, width: 2),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        game.playerWon ? 'BOOYAH! YOU WON!' : 'ELIMINATED',
                        style: TextStyle(
                          color: game.playerWon ? Colors.amber : Colors.redAccent,
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Kills: ${game.kills}',
                        style: const TextStyle(color: Colors.white, fontSize: 18),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.amber,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: game.restart,
                        child: const Text('PLAY AGAIN'),
                      ),
                    ],
                  ),
                ),
              );
            },
          },
        ),
      ),
    );
  }
}

class BattleRoyaleGame extends FlameGame with HasCollisionDetection, TapCallbacks {
  static const double mapSize = 1600;
  final Random rng = Random();

  late Player player;
  late JoystickComponent moveJoystick;
  late TextComponent hudText;

  double zoneRadius = 900;
  int kills = 0;
  bool playerWon = false;
  bool isGameOver = false;

  @override
  Future<void> onLoad() async {
    await super.onLoad();

    // Grass background map
    world.add(
      RectangleComponent(
        size: Vector2.all(mapSize),
        paint: Paint()..color = const Color(0xFF2E4D32),
      ),
    );

    // Safe zone circle
    world.add(SafeZoneComponent(this));

    // Player in center
    player = Player(position: Vector2(mapSize / 2, mapSize / 2));
    world.add(player);

    camera.follow(player);

    // Move Joystick (Left side)
    moveJoystick = JoystickComponent(
      knob: CircleComponent(
        radius: 22,
        paint: BasicPalette.white.withAlpha(200).paint(),
      ),
      background: CircleComponent(
        radius: 52,
        paint: BasicPalette.white.withAlpha(70).paint(),
      ),
      margin: const EdgeInsets.only(left: 40, bottom: 35),
    );
    camera.viewport.add(moveJoystick);

    // Fire Button (Right side)
    camera.viewport.add(
      FireButtonComponent(
        onFire: () => player.shoot(),
      ),
    );

    // HUD (Top-left)
    hudText = TextComponent(
      position: Vector2(20, 16),
      textRenderer: TextPaint(
        style: const TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.bold,
          shadows: [Shadow(color: Colors.black, blurRadius: 4)],
        ),
      ),
    );
    camera.viewport.add(hudText);

    _spawnBots(10);
  }

  void _spawnBots(int count) {
    for (int i = 0; i < count; i++) {
      final pos = Vector2(
        150 + rng.nextDouble() * (mapSize - 300),
        150 + rng.nextDouble() * (mapSize - 300),
      );
      world.add(EnemyBot(position: pos));
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (isGameOver) return;

    // Shrink safe zone slowly
    if (zoneRadius > 120) {
      zoneRadius -= 8 * dt;
    }

    // Zone damage to player
    final center = Vector2(mapSize / 2, mapSize / 2);
    if (player.position.distanceTo(center) > zoneRadius) {
      player.takeDamage(10 * dt);
    }

    final aliveBots = world.children.whereType<EnemyBot>().length;
    hudText.text = 'HP: ${player.hp.toInt()}  |  Alive: ${aliveBots + 1}  |  Kills: $kills';

    if (aliveBots == 0) {
      playerWon = true;
      endGame();
    }
  }

  void endGame() {
    if (isGameOver) return;
    isGameOver = true;
    pauseEngine();
    overlays.add('GameOver');
  }

  void restart() {
    overlays.remove('GameOver');
    world.children.whereType<EnemyBot>().toList().forEach((e) => e.removeFromParent());
    world.children.whereType<Bullet>().toList().forEach((b) => b.removeFromParent());
    player.position = Vector2(mapSize / 2, mapSize / 2);
    player.hp = 100;
    zoneRadius = 900;
    kills = 0;
    playerWon = false;
    isGameOver = false;
    _spawnBots(10);
    resumeEngine();
  }
}

class SafeZoneComponent extends PositionComponent {
  final BattleRoyaleGame gameRef;
  SafeZoneComponent(this.gameRef);

  @override
  void render(Canvas canvas) {
    final center = Offset(BattleRoyaleGame.mapSize / 2, BattleRoyaleGame.mapSize / 2);
    final paint = Paint()
      ..color = Colors.cyanAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6;
    canvas.drawCircle(center, gameRef.zoneRadius, paint);
  }
}

class Player extends PositionComponent with HasGameReference<BattleRoyaleGame> {
  double hp = 100;
  double speed = 220;
  Vector2 lastDir = Vector2(1, 0);

  Player({required Vector2 position})
      : super(position: position, size: Vector2.all(36), anchor: Anchor.center);

  @override
  void render(Canvas canvas) {
    final bodyPaint = Paint()..color = const Color(0xFF1E88E5);
    canvas.drawCircle(Offset(size.x / 2, size.y / 2), size.x / 2, bodyPaint);

    // Gun barrel indicator
    final dir = lastDir.normalized();
    final p1 = Offset(size.x / 2, size.y / 2);
    final p2 = p1 + Offset(dir.x * 24, dir.y * 24);
    canvas.drawLine(p1, p2, Paint()..color = Colors.black..strokeWidth = 6);
  }

  @override
  void update(double dt) {
    super.update(dt);
    final delta = game.moveJoystick.relativeDelta;
    if (delta.length > 0.1) {
      lastDir = delta.clone()..normalize();
      position.add(delta * speed * dt);
      position.x = position.x.clamp(20, BattleRoyaleGame.mapSize - 20);
      position.y = position.y.clamp(20, BattleRoyaleGame.mapSize - 20);
    }
  }

  void shoot() {
    if (game.isGameOver) return;
    game.world.add(
      Bullet(
        position: position.clone(),
        direction: lastDir.normalized(),
        fromPlayer: true,
      ),
    );
  }

  void takeDamage(double amount) {
    hp -= amount;
    if (hp <= 0) {
      hp = 0;
      game.playerWon = false;
      game.endGame();
    }
  }
}

class EnemyBot extends PositionComponent with HasGameReference<BattleRoyaleGame> {
  double hp = 50;
  double speed = 95;
  double shootCooldown = 1.5;

  EnemyBot({required Vector2 position})
      : super(position: position, size: Vector2.all(34), anchor: Anchor.center);

  @override
  void render(Canvas canvas) {
    canvas.drawCircle(
      Offset(size.x / 2, size.y / 2),
      size.x / 2,
      Paint()..color = Colors.redAccent,
    );
  }

  @override
  void update(double dt) {
    super.update(dt);
    final toPlayer = game.player.position - position;
    final dist = toPlayer.length;
    if (dist > 180) {
      position.add(toPlayer.normalized() * speed * dt);
    }
    shootCooldown -= dt;
    if (dist < 420 && shootCooldown <= 0) {
      shootCooldown = 1.8 + game.rng.nextDouble() * 1.2;
      game.world.add(
        Bullet(
          position: position.clone(),
          direction: toPlayer.normalized(),
          fromPlayer: false,
        ),
      );
    }
  }

  void takeDamage(double amount) {
    hp -= amount;
    if (hp <= 0) {
      game.kills++;
      removeFromParent();
    }
  }
}

class Bullet extends PositionComponent with HasGameReference<BattleRoyaleGame> {
  final Vector2 direction;
  final bool fromPlayer;
  double life = 2.0;

  Bullet({
    required Vector2 position,
    required this.direction,
    required this.fromPlayer,
  }) : super(position: position, size: Vector2.all(10), anchor: Anchor.center);

  @override
  void render(Canvas canvas) {
    canvas.drawCircle(
      Offset(size.x / 2, size.y / 2),
      5,
      Paint()..color = fromPlayer ? Colors.amber : Colors.orangeAccent,
    );
  }

  @override
  void update(double dt) {
    super.update(dt);
    position.add(direction * 520 * dt);
    life -= dt;
    if (life <= 0) {
      removeFromParent();
      return;
    }

    if (fromPlayer) {
      for (final bot in game.world.children.whereType<EnemyBot>().toList()) {
        if (bot.position.distanceTo(position) < 22) {
          bot.takeDamage(25);
          removeFromParent();
          return;
        }
      }
    } else {
      if (game.player.position.distanceTo(position) < 22) {
        game.player.takeDamage(8);
        removeFromParent();
      }
    }
  }
}

class FireButtonComponent extends PositionComponent
    with TapCallbacks, HasGameReference<BattleRoyaleGame> {
  final VoidCallback onFire;
  FireButtonComponent({required this.onFire})
      : super(size: Vector2.all(76), anchor: Anchor.center);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    position = Vector2(size.x - 85, size.y - 75);
  }

  @override
  void render(Canvas canvas) {
    canvas.drawCircle(
      Offset(size.x / 2, size.y / 2),
      size.x / 2,
      Paint()..color = Colors.red.withAlpha(180),
    );
    final tp = TextPainter(
      text: const TextSpan(
        text: 'FIRE',
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((size.x - tp.width) / 2, (size.y - tp.height) / 2));
  }

  @override
  void onTapDown(TapDownEvent event) {
    onFire();
  }
}
