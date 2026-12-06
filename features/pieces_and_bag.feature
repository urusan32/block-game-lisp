Feature: Pieces and the bag of 7
  The seven four-block shapes are dealt by a "bag of 7" randomizer and spawn
  horizontally centred in the top two rows.

  Scenario: Every group of 7 pieces contains each shape exactly once
    Given a random bag with seed 42
    Then each group of 7 among the first 70 pieces contains every shape once

  Scenario: The shuffle differs between bags
    Then two bags with seeds 1 and 2 give different orders

  Scenario Outline: Each piece spawns centred in the top two rows
    Given a new game with the pieces <piece>
    Then the top of the board should be:
      """
      <row 1>
      <row 2>
      ..........
      """

    Examples:
      | piece | row 1      | row 2      |
      | I     | ...@@@@... | .......... |
      | O     | ....@@.... | ....@@.... |
      | T     | ....@..... | ...@@@.... |
      | S     | ....@@.... | ...@@..... |
      | Z     | ...@@..... | ....@@.... |
      | J     | ...@...... | ...@@@.... |
      | L     | .....@.... | ...@@@.... |

  Scenario: The next piece is known in advance
    Given a new game with the pieces T, O, I
    Then the current piece should be T
    And the next piece should be O
    When the player presses Space
    Then the current piece should be O
    And the next piece should be I
