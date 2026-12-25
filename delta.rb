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

BARK_DURATION = 18
BARK_COOLDOWN = 28
BARK_RANGE = 340

OBSTACLE_TYPES = [
  { path: "images/cone.png", width: 96, height: 128, inset_x: 20, inset_y: 16, kind: :jump },
  { path: "images/hydrant.png", width: 88, height: 120, inset_x: 18, inset_y: 14, kind: :jump },
  { path: "images/cat.png", width: 104, height: 112, inset_x: 14, inset_y: 8, kind: :cat }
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

def bark_key?(event)
  event.key == "left shift" || event.key == "right shift"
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
        ],
        bark: [
          { x: 1520, y: 0, width: 530, height: HERO_HEIGHT, time: 90 },
          { x: 2050, y: 0, width: 530, height: HERO_HEIGHT, time: 90 }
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
    @bark_timer = 0
    @bark_cooldown = 0
    @sprite.play(animation: :run, loop: true)
  end

  def jump
    return unless @grounded

    @vy = JUMP_VELOCITY
    @grounded = false
    play_motion_animation unless barking?
  end

  def bark
    return false if @bark_cooldown.positive?

    @bark_timer = BARK_DURATION
    @bark_cooldown = BARK_COOLDOWN
    @sprite.play(animation: :bark, loop: true)
    true
  end

  def barking?
    @bark_timer.positive?
  end

  def update
    @bark_cooldown -= 1 if @bark_cooldown.positive?
    if @bark_timer.positive?
      @bark_timer -= 1
      play_motion_animation if @bark_timer.zero?
    end

    return if @grounded

    @vy += GRAVITY
    @sprite.y += @vy
    @sprite.y = 0 if @sprite.y.negative?
    return if @sprite.y < GROUND_Y

    @sprite.y = GROUND_Y
    @vy = 0.0
    @grounded = true
    play_motion_animation unless barking?
  end

  def hitbox
    {
      x: @sprite.x + HITBOX_OFFSET_X,
      y: @sprite.y + HITBOX_OFFSET_Y,
      w: HITBOX_WIDTH,
      h: HITBOX_HEIGHT
    }
  end

  def bark_reach
    @sprite.x + 500 + BARK_RANGE
  end

  private

  def play_motion_animation
    @sprite.play(animation: @grounded ? :run : :jump, loop: true)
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
    @scared = false
    @x = WIDTH + 80
  end

  def active?
    @active
  end

  def cat?
    @active && @type[:kind] == :cat
  end

  def scared?
    @scared
  end

  def spawn(x, kind: nil)
    hide
    @type_index = if kind
                    OBSTACLE_TYPES.index { |type| type[:kind] == kind } || 0
                  else
                    rand(OBSTACLE_TYPES.length)
                  end
    @type = OBSTACLE_TYPES[@type_index]
    @image = @images[@type_index]
    @x = x
    @scared = false
    @image.x = @x
    @image.y = GROUND_LINE - @type[:height]
    @image.add
    @active = true
  end

  def scare
    return unless cat?
    return if @scared

    @scared = true
  end

  def in_bark_range?(reach_x)
    cat? && !@scared && @x < reach_x && (@x + @type[:width]) > HERO_X
  end

  def update(speed)
    return unless @active

    if @scared
      @x += 11
      @image.x = @x
      @image.y -= 9
      hide if @x > WIDTH || @image.y + @type[:height] < 0
      return
    end

    @x -= speed
    @image.x = @x
    hide if @x + @type[:width] < 0
  end

  def hide
    @images.each(&:remove)
    @active = false
    @scared = false
  end

  def hitbox
    if @type[:kind] == :cat
      {
        x: @x + @type[:inset_x],
        y: 0,
        w: @type[:width] - (@type[:inset_x] * 2),
        h: HEIGHT
      }
    else
      {
        x: @x + @type[:inset_x],
        y: @image.y + @type[:inset_y],
        w: @type[:width] - (@type[:inset_x] * 2),
        h: @type[:height] - @type[:inset_y]
      }
    end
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

    @bark_sound = Sound.new("sounds/bark.wav")
    @bark_sound.volume = 100

    @score_text = Text.new("Wynik: 0", x: 24, y: 16, size: 28, color: "#1B2A22", z: 6, show: false)
    @best_text = Text.new("Rekord: 0", x: 24, y: 50, size: 22, color: "#1B2A22", z: 6, show: false)

    @overlay = Rectangle.new(
      x: 0, y: 0, width: WIDTH, height: HEIGHT,
      color: "black", opacity: 0.45, z: 10
    )
    @title = Text.new("Delta the Boxer", size: 58, color: "white", z: 20)
    @subtitle = Text.new("Naciśnij SPACJĘ, żeby zacząć", size: 28, color: "white", z: 20)
    @hint = Text.new("SPACJA — skok     SHIFT — szczekanie     ESC — wyjście", size: 20, color: "#F4F1DE", z: 20)
    show_menu
  end

  def handle_key(event)
    Window.close if event.key == "escape"

    if bark_key?(event)
      bark if @state == :playing
      return
    end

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
    scare_cats if @hero.barking?
    spawn_obstacles
    refresh_hud
    end_run if hit?
  end

  def bark
    return unless @hero.bark

    @bark_sound.play
    scare_cats
  end

  def scare_cats
    reach = @hero.bark_reach
    @obstacles.each { |obstacle| obstacle.scare if obstacle.in_bark_range?(reach) }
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
    @obstacles.any? do |obstacle|
      obstacle.active? && !obstacle.scared? && aabb_overlap?(hero_box, obstacle.hitbox)
    end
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
    @subtitle.text = "Pachołki przeskocz, na kota naszczekaj Shiftem"
    @hint.text = "SPACJA — skok     SHIFT — szczekanie     ESC — wyjście"
    present_overlay(188, 280, 340)
  end

  def show_game_over
    @title.text = "Koniec gry"
    @subtitle.text = "Wynik: #{@score / 6}    Rekord: #{@best}"
    @hint.text = "SPACJA — jeszcze raz     SHIFT — szczekanie     ESC — wyjście"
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
