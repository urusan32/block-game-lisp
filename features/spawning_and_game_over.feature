Feature: Spawning and game over
  A new piece spawns centred in the top two rows. If that position is
  blocked, column offsets 0, -1, +1, -2, +2, ... are tried. If nothing fits,
  the game ends.

  Scenario Outline: A blocked spawn position moves the piece to the nearest free columns
    Given a new game with the pieces O
    And the top of the board is:
      """
      <blocked>
      ..........
      """
    When a new O piece spawns
    Then the top of the board should be:
      """
      <result>
      """
    And the game should not be over

    Examples:
      | blocked    | result     |
      | ....#..... | ....#@@... |
      | .....#.... | ...@@#.... |
      | ...###.... | ...###@@.. |
      | #######... | #######@@. |
      | ...####### | .@@####### |

  Scenario: The game ends when no spawn position fits
    Given a new game with the pieces O
    And the top of the board is:
      """
      #.#.#.#.#.
      """
    When a new O piece spawns
    Then the game should be over
    And the screen should be game-over
    And the game-over sound should have played
    And no music should be playing

  Scenario: Stacking up to the top ends the game
    Given a new game with the pieces O
    And the top of the board is:
      """
      ###....###
      ###....###
      #########.
      """
    When the player presses Space
    Then the game should be over
    And the screen should be game-over
