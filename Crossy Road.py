#Crossy Road, use on Replit, VS code didn't support TK 

#all import
import time
from turtle import Screen
from turtle import Turtle
import time
import random
import os


#all variable
COLORS = ["red", "orange", "yellow", "green", "blue", "purple"]
STARTING_MOVE_DISTANCE = 5
MOVE_INCREMENT = 10
FONT = ("Courier", 24, "bold")
ENDING_FONT = ("Times New Roman", 20, "italic")
STARTING_POSITION = (0, -280)
MOVE_DISTANCE = 4
TURN_DEGREES = 20
FINISH_LINE_Y = 280
EDGE_LINE_X = 299


#All class
class CarManager(Turtle):
  
    
  def __init__(self):
    super().__init__()
    self.all_cars = []
    self.cars_speed = STARTING_MOVE_DISTANCE
  
  cars_speed = STARTING_MOVE_DISTANCE
    
  def create_cars(self):
    random_chance = random.randint(1,6)
    if random_chance <= 2 :
      new_car = Turtle("square")
      new_car.shapesize(stretch_wid=1, stretch_len=2)
      new_car.penup()
      new_car.color(random.choice(COLORS))
      random_y = random.randint(-250, 250)
      new_car.goto(300, random_y)
      self.all_cars.append(new_car)

  def move_cars(self):
      for car in self.all_cars:
        car.backward(self.cars_speed)

  def level_up(self):
    self.cars_speed += MOVE_INCREMENT

class Scoreboard(Turtle):
  
  def __init__(self):
    super().__init__()
    self.penup()
    self.level = 1
    self.hideturtle()
    self.goto(-280, 250)
    self.update_scoreboard()

  def update_scoreboard(self):
    self.clear()
    self.write(f"Level: {self.level}", align="left", font=FONT)
    
  def increase_level(self):
    self.level = self.level + 1
    self.update_scoreboard()

  def game_over(self):
    self.clear()
    self.goto(0, 250)
    self.write(f"Game Over, your highest is Level {self.level}", align="center", font=ENDING_FONT)

class Player(Turtle):

  def __init__(self):
    super().__init__()
    self.shape("turtle")
    self.penup()
    self.goto(STARTING_POSITION)
    self.setheading(90)

  def go_up(self):
    self.forward(MOVE_DISTANCE)
  def go_down(self):
    self.backward(MOVE_DISTANCE)
  def go_left(self):
    self.left(TURN_DEGREES)
  def go_right(self):
    self.right(TURN_DEGREES)

  def go_to_start(self):
    self.goto(STARTING_POSITION)

  def is_at_finish_line(self):
    return self.ycor() > FINISH_LINE_Y

  def cross_the_edge(self):
    return self.xcor() > abs(EDGE_LINE_X)
  
#set run game commend
def main_game_system():
  

  screen = Screen()
  screen.setup(width=600, height=600)
  screen.tracer(0)
  
  player = Player()
  car_manager = CarManager()
  scoreboard = Scoreboard()
  
  screen.listen()
  screen.onkey(player.go_up, "Up")
  screen.onkey(player.go_down, "Down")
  screen.onkey(player.go_left, "Left")
  screen.onkey(player.go_right, "Right")
  
  game_is_on = True
  while game_is_on:
      time.sleep(0.1)
      screen.update()
  
      car_manager.create_cars()
      car_manager.move_cars()
  
      for car in car_manager.all_cars:
        if car.distance(player) < 20:
          game_is_on = False
          scoreboard.game_over()
  
      if player.cross_the_edge():
        player.go_to_start()
  
      if player.is_at_finish_line():
        player.go_to_start()
        car_manager.level_up()
        scoreboard.increase_level()
  screen.exitonclick()

def intro_of_game():

  import time
  import os

  WAIT_TIME = 5

  
  INTRO_TEXT = """ 
  Hi, welcome to this Python version of Crossy Road, made by shimobri.
  This is one of the project in Python 100 day, so dont said that I copy the game or copy the project."""
  print(INTRO_TEXT)
  time.sleep(WAIT_TIME)
  os.system('clear')
  
  GAME_INTRODUCE = """
  Now we'll tell u about how to play this game.
  - Moving, using "Up" and "Down" key to move backward and forward, and use "Left" and "Right" key to turn.
  - Levels, this game have NO maximum levels, just try your best and reach as high as you can. You get into next level by touching the edge at the top, just cross to the other side.
  - Cars, the Crossy Road won't be the real Crossy Road if there is no car, trying to dodge the car while on your way to the other side."""
  print(GAME_INTRODUCE)
  time.sleep(WAIT_TIME)
  os.system('clear')

  FINAL_TEXT = """
  I tell you all you need to play this game, now I shall wish you enjoy this game and have fun. Remember you can leave which level is your best record at comments."""
  print(FINAL_TEXT)
  time.sleep(WAIT_TIME)
  os.system('clear')



#run it
intro_of_game()
main_game_system()