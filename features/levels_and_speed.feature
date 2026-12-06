Feature: Levels and speed
  Level = starting level + (lines cleared / 10), rounded down. The gravity
  interval gets shorter as the level increases.

  Scenario Outline: Level and gravity interval
    Given a new game starting at level <start> with the pieces T
    And <lines> lines have already been cleared
    Then the level should be <level>
    And the gravity interval should be <interval> ms

    Examples:
      | start | lines | level | interval |
      | 0     | 0     | 0     | 800      |
      | 0     | 9     | 0     | 800      |
      | 0     | 10    | 1     | 720      |
      | 2     | 0     | 2     | 630      |
      | 3     | 0     | 3     | 550      |
      | 4     | 0     | 4     | 470      |
      | 5     | 0     | 5     | 380      |
      | 6     | 0     | 6     | 300      |
      | 7     | 0     | 7     | 220      |
      | 8     | 0     | 8     | 130      |
      | 9     | 0     | 9     | 100      |
      | 9     | 10    | 10    | 80       |
      | 9     | 39    | 12    | 80       |
      | 9     | 40    | 13    | 70       |
      | 9     | 69    | 15    | 70       |
      | 9     | 70    | 16    | 50       |
      | 9     | 200   | 29    | 50       |

  Scenario: A higher starting level makes pieces fall faster
    Given a new game starting at level 9 with the pieces O
    When 100 ms pass
    Then the top of the board should be:
      """
      ..........
      ....@@....
      ....@@....
      """
