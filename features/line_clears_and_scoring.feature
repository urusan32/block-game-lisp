Feature: Line clears and scoring
  Full rows are cleared and the rows above move down. Clearing 1, 2, 3 or 4
  lines scores 100, 300, 500 or 800 points times (level + 1), using the level
  before the clear.

  Scenario Outline: Clearing lines with a vertical I piece
    Given a new game starting at level <level> with the pieces I, O
    And the bottom <rows> rows are filled except column 9
    When the piece falls one row
    And the player presses X
    And the player presses Right 4 times
    And the player presses Space
    Then the lines cleared should be <rows>
    # The hard drop of 16 rows scores 32 points on top of the line clear.
    And the score should be <score>

    Examples:
      | rows | level | score |
      | 1    | 0     | 132   |
      | 2    | 0     | 332   |
      | 3    | 0     | 532   |
      | 4    | 0     | 832   |
      | 4    | 5     | 4832  |
      | 2    | 9     | 3032  |

  Scenario: Rows above a cleared row move down
    Given a new game with the pieces O, I
    And the board is:
      """
      #.........
      ########..
      """
    When the player presses Right 4 times
    And the player presses Space
    Then the lines cleared should be 1
    And the score should be 136
    And the bottom of the board should be:
      """
      ..........
      #.......##
      """
    And the clear sound should have played
    And the lock sound should not have played

  Scenario: Rows that aren't full stay
    Given a new game with the pieces I, O
    And the board is:
      """
      #########.
      ####.####.
      #########.
      """
    When the piece falls one row
    And the player presses X
    And the player presses Right 4 times
    And the player presses Space
    Then the lines cleared should be 2
    And the bottom of the board should be:
      """
      ..........
      .........#
      ####.#####
      """

  Scenario: Clearing four lines plays a special sound
    Given a new game with the pieces I, O
    And the bottom 4 rows are filled except column 9
    When the piece falls one row
    And the player presses X
    And the player presses Right 4 times
    And the player presses Space
    Then the clear-four sound should have played
    And the board should be empty

  Scenario: The clear that reaches a new level scores at the old level
    Given a new game with the pieces I, O
    And 8 lines have already been cleared
    And the bottom 4 rows are filled except column 9
    When the piece falls one row
    And the player presses X
    And the player presses Right 4 times
    And the player presses Space
    Then the score should be 832
    And the lines cleared should be 12
    And the level should be 1
    And the level-up sound should have played
