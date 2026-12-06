Feature: Gravity and locking
  Pieces fall one row per gravity tick. On a tick, if the piece can't move
  down, it locks in place. Between ticks the player can still slide and
  rotate a piece that is resting on the stack.

  Scenario: At level 0 the piece falls one row every 800 ms
    Given a new game with the pieces O
    When 799 ms pass
    Then the top of the board should be:
      """
      ....@@....
      ....@@....
      ..........
      """
    When 1 ms passes
    Then the top of the board should be:
      """
      ..........
      ....@@....
      ....@@....
      """

  Scenario: A piece locks on the first tick where it can't move down
    Given a new game with the pieces O, I
    And the board is:
      """
      #########.
      """
    When 13600 ms pass
    Then the bottom of the board should be:
      """
      ....@@....
      ....@@....
      #########.
      """
    When 799 ms pass
    Then the bottom of the board should be:
      """
      ....@@....
      ....@@....
      #########.
      """
    And the current piece should be O
    When 1 ms passes
    Then the bottom of the board should be:
      """
      ....##....
      ....##....
      #########.
      """
    And the current piece should be I
    And the lock sound should have played

  Scenario: A resting piece can still slide before the next tick
    Given a new game with the pieces O, I
    And the board is:
      """
      ########..
      """
    When 13600 ms pass
    And the player presses Right 4 times
    Then the bottom of the board should be:
      """
      ........@@
      ........@@
      ########..
      """
    When 800 ms pass
    Then the bottom of the board should be:
      """
      ..........
      ........@@
      ########@@
      """
    When 800 ms pass
    Then the lines cleared should be 1
    And the bottom of the board should be:
      """
      ..........
      ........##
      """

  Scenario: A resting piece can still rotate before the next tick
    Given a new game with the pieces T, O
    And the board is:
      """
      ...#.#....
      """
    When 13600 ms pass
    Then the bottom of the board should be:
      """
      ....@.....
      ...@@@....
      ...#.#....
      """
    When the player presses X
    And the player presses X
    Then the bottom of the board should be:
      """
      ..........
      ...@@@....
      ...#@#....
      """
    When 800 ms pass
    Then the current piece should be O
    And the bottom of the board should be:
      """
      ..........
      ...###....
      ...###....
      """
