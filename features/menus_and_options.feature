Feature: Menus, options and pausing

  Scenario: The game opens on the main menu
    Then the screen should be main-menu
    And the menu selection should be "Start"
    And the menu theme should be playing

  Scenario: Up and Down move through the main menu and wrap around
    When the player presses Down
    Then the menu selection should be "High Scores"
    When the player presses Down 2 times
    Then the menu selection should be "Exit"
    When the player presses Down
    Then the menu selection should be "Start"
    When the player presses Up
    Then the menu selection should be "Exit"

  Scenario: Exit quits the game
    When the player presses Up
    And the player presses Enter
    Then the game should quit

  Scenario: Start begins a game with the game theme
    When the player presses Enter
    Then the screen should be playing
    And the level should be 0
    And the game theme should be playing

  Scenario: The starting level option sets the level of a new game
    When the player presses Down 2 times
    And the player presses Enter
    Then the screen should be options
    And the selected option should be "Music"
    When the player presses Down 3 times
    Then the selected option should be "Starting level"
    When the player presses Right 3 times
    Then the option "Starting level" should be "3"
    When the player presses Esc
    Then the screen should be main-menu
    When the player presses Up 2 times
    And the player presses Enter
    Then the screen should be playing
    And the level should be 3

  Scenario: Default options
    Then the option "Music" should be "on"
    And the option "Music volume" should be "7"
    And the option "Sound effects" should be "on"
    And the option "Starting level" should be "0"

  Scenario: Switches toggle with Enter, Left or Right
    When the player presses Down 2 times
    And the player presses Enter
    And the player presses Enter
    Then the option "Music" should be "off"
    When the player presses Left
    Then the option "Music" should be "on"
    When the player presses Down 2 times
    And the player presses Right
    Then the option "Sound effects" should be "off"

  Scenario: Numbers stop at their limits with Left and Right
    When the player presses Down 2 times
    And the player presses Enter
    And the player presses Down
    And the player presses Right 5 times
    Then the option "Music volume" should be "10"
    When the player presses Left 12 times
    Then the option "Music volume" should be "0"
    When the player presses Down 2 times
    And the player presses Right 12 times
    Then the option "Starting level" should be "9"

  Scenario: Enter steps a number and wraps around
    When the player presses Down 2 times
    And the player presses Enter
    And the player presses Up
    Then the selected option should be "Starting level"
    When the player presses Enter 9 times
    Then the option "Starting level" should be "9"
    When the player presses Enter
    Then the option "Starting level" should be "0"

  Scenario: Turning sound effects off silences them
    When the player presses Down 2 times
    And the player presses Enter
    And the player presses Down 2 times
    And the player presses Enter
    And the player presses Esc
    And no sounds have played yet
    And the player presses Up 2 times
    And the player presses Enter
    And the player presses Left
    Then the screen should be playing
    And the move sound should not have played

  Scenario: Pausing freezes the game and hides it
    Given a new game with the pieces O
    When the player presses Esc
    Then the screen should be paused
    When 5000 ms pass
    And the player presses Left
    Then the screen should be paused
    When the player presses P
    Then the screen should be playing
    And the top of the board should be:
      """
      ....@@....
      ....@@....
      """

  Scenario: P also pauses
    Given a new game with the pieces O
    When the player presses P
    Then the screen should be paused
    When the player presses Esc
    Then the screen should be playing

  Scenario: Q while paused quits to the main menu
    Given a new game with the pieces O
    When the player presses Esc
    And the player presses Q
    Then the screen should be main-menu

  Scenario: Q does nothing while playing
    Given a new game with the pieces O
    When the player presses Q
    Then the screen should be playing

  Scenario: Keys held when pausing are released
    Given a new game with the pieces O
    When the player holds Left
    And the player presses Esc
    And the player presses Esc
    And 500 ms pass
    Then the top of the board should be:
      """
      ...@@.....
      ...@@.....
      """
