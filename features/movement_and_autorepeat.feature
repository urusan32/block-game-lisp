Feature: Moving sideways
  Left and Right move the piece one column. Holding the key repeats the move
  after 170 ms, then every 50 ms.

  Background:
    Given a new game with the pieces O

  Scenario: Tapping Left moves the piece one column
    When the player presses Left
    Then the top of the board should be:
      """
      ...@@.....
      ...@@.....
      """
    And the move sound should have played

  Scenario: The piece can't move through a wall
    When the player presses Left 10 times
    Then the top of the board should be:
      """
      @@........
      @@........
      """

  Scenario: The piece can't move into the stack
    Given the top of the board is:
      """
      ..........
      .......#..
      """
    When the player presses Right 3 times
    Then the top of the board should be:
      """
      .....@@...
      .....@@#..
      """
    When the player presses Left
    Then the top of the board should be:
      """
      ....@@....
      ....@@.#..
      """

  Scenario: Holding a direction repeats after 170 ms, then every 50 ms
    When the player holds Right
    Then the top of the board should be:
      """
      .....@@...
      """
    When 169 ms pass
    Then the top of the board should be:
      """
      .....@@...
      """
    When 1 ms passes
    Then the top of the board should be:
      """
      ......@@..
      """
    When 50 ms pass
    Then the top of the board should be:
      """
      .......@@.
      """
    When 50 ms pass
    Then the top of the board should be:
      """
      ........@@
      """

  Scenario: Releasing the key stops the repeat
    When the player holds Left
    And 100 ms pass
    And the player releases Left
    And 300 ms pass
    Then the top of the board should be:
      """
      ...@@.....
      """

  Scenario: The most recently pressed direction wins
    When the player holds Left
    And the player holds Right
    Then the top of the board should be:
      """
      ....@@....
      """
    When 170 ms pass
    Then the top of the board should be:
      """
      .....@@...
      """
    When the player releases Right
    And 170 ms pass
    Then the top of the board should be:
      """
      ....@@....
      """

  Scenario: Releasing the other direction doesn't restart the repeat
    When the player holds Left
    And the player holds Right
    And 100 ms pass
    And the player releases Left
    And 70 ms pass
    Then the top of the board should be:
      """
      .....@@...
      """
