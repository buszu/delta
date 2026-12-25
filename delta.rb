# frozen_string_literal: true

require "ruby2d"

WIDTH = 1280
HEIGHT = 640
TILE_WIDTH = 360

HERO_X = 50
HERO_HEIGHT = 449
GROUND_Y = HEIGHT - HERO_HEIGHT
GROUND_LINE = HEIGHT - 8

GRAVITY = 0.54
JUMP_VELOCITY = -14.8
BASE_SPEED = 7.5
MAX_SPEED = 13.0
MENU_SCROLL = 2.4

HITBOX_OFFSET_X = 175
HITBOX_OFFSET_Y = 64
HITBOX_WIDTH = 155
HITBOX_HEIGHT = 318

OBSTACLE_TYPES = [
  { path: "images/cone.png", width: 96, height: 128, inset_x: 20, inset_y: 16 },
  { path: "images/hydrant.png", width: 88, height: 120, inset_x: 18, inset_y: 14 }
].freeze

set title: "Delta the Boxer"
set width: WIDTH
set height: HEIGHT
set background: "#4EC0CA"
set fps_cap: 60

def aabb_overlap?(a, b)
  a[:x] < b[:x] + b[:w] &&
    a[:x] + a[:w] > b[:x] &&
    a[:y] < b[:y] + b[:h] &&
    a[:y] + a[:h] > b[:y]
end

def jump_key?(event)
  event.key == "space" || event.key == "up"
end

def center_text(text, y)
  text.x = (WIDTH - text.width) / 2.0
  text.y = y
end

class ScrollingBackground
  def initialize
    count = (WIDTH / TILE_WIDTH.to_f).ceil + 1
    @tiles = Array.new(count) do |i|
      Image.new(
        "images/land_tile.png",
        x: i * TILE_WIDTH,
        y: 0,
        width: TILE_WIDTH,
        height: HEIGHT,
        z: 0
      )
    end
  end

  def update(speed)
    @tiles.each { |tile| tile.x -= speed }
    @tiles.each do |tile|
      tile.x += @tiles.length * TILE_WIDTH if tile.x <= -TILE_WIDTH
    end
  end
end

class Hero
  attr_reader :sprite

  def initialize
    @sprite = Sprite.new(
      "images/delta_sheet.png",
      x: HERO_X,
      y: GROUND_Y,
      z: 3,
      time: 140,
      animations: {
        run: [
          { x: 0, y: 0, width: 459, height: HERO_HEIGHT },
          { x: 460, y: 0, width: 530, height: HERO_HEIGHT }
        ],
        jump: [
          { x: 990, y: 0, width: 530, height: HERO_HEIGHT }
        ]
      }
    )
    reset
  end

  def reset
    @sprite.x = HERO_X
    @sprite.y = GROUND_Y
    @vy = 0.0
    @grounded = true
    @sprite.play(animation: :run, loop: true)
  end

  def jump
    return unless @grounded

    @vy = JUMP_VELOCITY
    @grounded = false
    @sprite.play(animation: :jump, loop: true)
  end

  def update
    return if @grounded

    @vy += GRAVITY
    @sprite.y += @vy
    @sprite.y = 0 if @sprite.y.negative?
    return if @sprite.y < GROUND_Y

    @sprite.y = GROUND_Y
    @vy = 0.0
    @grounded = true
    @sprite.play(animation: :run, loop: true)
  end

  def hitbox
    {
      x: @sprite.x + HITBOX_OFFSET_X,
      y: @sprite.y + HITBOX_OFFSET_Y,
      w: HITBOX_WIDTH,
      h: HITBOX_HEIGHT
    }
  end
end

class Obstacle
  attr_reader :x

  def initialize
    @images = OBSTACLE_TYPES.map do |type|
      Image.new(
        type[:path],
        width: type[:width],
        height: type[:height],
        z: 2,
        show: false
      )
    end
    @active = false
    @x = WIDTH + 80
  end

  def active?
    @active
  end

  def spawn(x)
    hide
    @type_index = rand(OBSTACLE_TYPES.length)
    @type = OBSTACLE_TYPES[@type_index]
    @image = @images[@type_index]
    @x = x
    @image.x = @x
    @image.y = GROUND_LINE - @type[:height]
    @image.add
    @active = true
  end

  def update(speed)
    return unless @active

    @x -= speed
    @image.x = @x
    hide if @x + @type[:width] < 0
  end

  def hide
    @images.each(&:remove)
    @active = false
  end

  def hitbox
    {
      x: @x + @type[:inset_x],
      y: @image.y + @type[:inset_y],
      w: @type[:width] - (@type[:inset_x] * 2),
      h: @type[:height] - @type[:inset_y]
    }
  end
end

class Game
  def initialize
    @background = ScrollingBackground.new
    @hero = Hero.new
    @obstacles = Array.new(3) { Obstacle.new }
    @state = :menu
    @score = 0
    @best = 0
    @speed = BASE_SPEED
    @spawn_timer = 0

    @score_text = Text.new("Wynik: 0", x: 24, y: 16, size: 28, color: "#1B2A22", z: 6, show: false)
    @best_text = Text.new("Rekord: 0", x: 24, y: 50, size: 22, color: "#1B2A22", z: 6, show: false)

    @overlay = Rectangle.new(
      x: 0, y: 0, width: WIDTH, height: HEIGHT,
      color: "black", opacity: 0.45, z: 10
    )
    @title = Text.new("Delta the Boxer", size: 58, color: "white", z: 20)
    @subtitle = Text.new("Naciśnij SPACJĘ, żeby zacząć", size: 28, color: "white", z: 20)
    @hint = Text.new("SPACJA lub STRZAŁKA W GÓRĘ — skok     ESC — wyjście", size: 20, color: "#F4F1DE", z: 20)
    show_menu
  end

  def handle_key(event)
    close if event.key == "escape"
    return unless jump_key?(event)

    case @state
    when :menu, :game_over
      start_run
    when :playing
      @hero.jump
    end
  end

  def update
    case @state
    when :menu
      @background.update(MENU_SCROLL)
    when :playing
      step_play
    when :game_over
      @background.update(0)
    end
  end

  private

  def start_run
    @state = :playing
    @score = 0
    @speed = BASE_SPEED
    @spawn_timer = 40
    @hero.reset
    @obstacles.each(&:hide)
    hide_overlay
    refresh_hud
    @score_text.add
    @best_text.add
  end

  def step_play
    @score += 1
    @speed = [BASE_SPEED + (@score / 280.0), MAX_SPEED].min
    @background.update(@speed * 0.55)
    @hero.update
    @obstacles.each { |obstacle| obstacle.update(@speed) }
    spawn_obstacles
    refresh_hud
    end_run if hit?
  end

  def spawn_obstacles
    @spawn_timer -= 1
    return if @spawn_timer.positive?

    idle = @obstacles.find { |obstacle| !obstacle.active? }
    return unless idle

    idle.spawn(WIDTH + rand(30..140))
    gap = [520 - (@score / 22.0), 340].max
    @spawn_timer = (gap / @speed).round + rand(0..18)
  end

  def hit?
    hero_box = @hero.hitbox
    @obstacles.any? { |obstacle| obstacle.active? && aabb_overlap?(hero_box, obstacle.hitbox) }
  end

  def end_run
    @state = :game_over
    @best = [@best, @score / 6].max
    refresh_hud
    show_game_over
  end

  def refresh_hud
    @score_text.text = "Wynik: #{@score / 6}"
    @best_text.text = "Rekord: #{@best}"
  end

  def show_menu
    @title.text = "Delta the Boxer"
    @subtitle.text = "Naciśnij SPACJĘ, żeby zacząć"
    @hint.text = "SPACJA lub STRZAŁKA W GÓRĘ — skok     ESC — wyjście"
    present_overlay(188, 280, 340)
  end

  def show_game_over
    @title.text = "Koniec gry"
    @subtitle.text = "Wynik: #{@score / 6}    Rekord: #{@best}"
    @hint.text = "SPACJA — jeszcze raz     ESC — wyjście"
    present_overlay(200, 290, 350)
  end

  def present_overlay(title_y, subtitle_y, hint_y)
    @overlay.add
    center_text(@title, title_y)
    center_text(@subtitle, subtitle_y)
    center_text(@hint, hint_y)
    @title.add
    @subtitle.add
    @hint.add
  end

  def hide_overlay
    @overlay.remove
    @title.remove
    @subtitle.remove
    @hint.remove
  end
end

game = Game.new

on :key_down do |event|
  game.handle_key(event)
end

update do
  game.update
end

show
