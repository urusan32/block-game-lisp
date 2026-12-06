Feature: Soft drop and hard drop
  Holding Down shortens the tick interval to 50 ms and scores 1 point per row.
  Space drops the piece as far as it can go, locks it at once and scores
  2 points per row.

  Scenario: Holding Down drops the piece every 50 ms
    Given a new game with the pieces O
    When the player holds Down
    Then the gravity interval should be 50 ms
    When 100 ms pass
    Then the top of the board should be:
      """
      ..........
      ..........
      ....@@....
      ....@@....
      """
    And the score should be 2

  Scenario: Releasing Down returns to the normal speed
    Given a new game with the pieces O
    When the player holds Down
    And 50 ms pass
    And the player releases Down
    Then the gravity interval should be 800 ms
    When 799 ms pass
    Then the top of the board should be:
      """
      ..........
      ....@@....
      ....@@....
      ..........
      """
    And the score should be 1

  Scenario: Soft drop still locks on a failed tick
    Given a new game with the pieces O, T
    When the player holds Down
    And 900 ms pass
    Then the bottom of the board should be:
      """
      ....@@....
      ....@@....
      """
    And the score should be 18
    When 50 ms pass
    Then the bottom of the board should be:
      """
      ....##....
      ....##....
      """
    And the current piece should be T
    And the score should be 18

  Scenario: Hard drop drops and locks immediately
    Given a new game with the pieces O, T
    When the player presses Space
    Then the bottom of the board should be:
      """
      ..........
      ....##....
      ....##....
      """
    And the current piece should be T
    And the score should be 36
    And the lock sound should have played

  Scenario: Hard drop scores 2 points per row actually dropped
    Given a new game with the pieces O, T
    And the bottom 10 rows are filled except column 0
    When the player presses Space
    Then the score should be 16
    And the top of the board should be:
      """
      ....@.....
      ...@@@....
      ..........
      ..........
      ..........
      ..........
      ..........
      ..........
      ....##....
      ....##....
      .#########
      """
