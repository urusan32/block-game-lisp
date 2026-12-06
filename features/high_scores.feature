Feature: High scores
  The top 10 scores are kept in scores.txt, one per line as
  "INITIALS SCORE LEVEL". A score that makes the top 10 asks for three
  initials and is added to the list.

  Scenario: Loading the scores file
    Given the scores file contains:
      """
      ABC 12400 7
      XYZ 500 0
      """
    When the high scores are loaded
    Then the high score list should be:
      | Initials | Score | Level |
      | ABC      | 12400 | 7     |
      | XYZ      | 500   | 0     |

  Scenario: Lines that can't be read are skipped
    Given the scores file contains:
      """
      ABC 12400 7
      this is not a score
      AB 100 1
      DEF lots 2
      GHI 300 x
      JKL 200 3 extra
      abc 100 1

      MNO 900 4
      """
    When the high scores are loaded
    Then the high score list should be:
      | Initials | Score | Level |
      | ABC      | 12400 | 7     |
      | MNO      | 900   | 4     |

  Scenario: Scores are listed highest first
    Given the scores file contains:
      """
      LOW 100 0
      TOP 9000 5
      MID 4000 3
      """
    When the high scores are loaded
    Then the high score list should be:
      | Initials | Score | Level |
      | TOP      | 9000  | 5     |
      | MID      | 4000  | 3     |
      | LOW      | 100   | 0     |

  Scenario: A missing file means an empty list
    Given there is no scores file
    When the high scores are loaded
    Then the high score list should be empty

  Scenario: Only the top 10 are kept
    Given the scores file contains:
      """
      AAA 100 0
      BBB 200 0
      CCC 300 0
      DDD 400 0
      EEE 500 0
      FFF 600 0
      GGG 700 0
      HHH 800 0
      III 900 0
      JJJ 1000 0
      KKK 1100 0
      LLL 1200 0
      """
    When the high scores are loaded
    Then the high score list should have 10 entries
    And the high score list should be:
      | Initials | Score | Level |
      | LLL      | 1200  | 0     |
      | KKK      | 1100  | 0     |
      | JJJ      | 1000  | 0     |
      | III      | 900   | 0     |
      | HHH      | 800   | 0     |
      | GGG      | 700   | 0     |
      | FFF      | 600   | 0     |
      | EEE      | 500   | 0     |
      | DDD      | 400   | 0     |
      | CCC      | 300   | 0     |

  Scenario: A top-10 score asks for initials and is saved
    Given the high score list is:
      | Initials | Score | Level |
      | AAA      | 5000  | 3     |
      | BBB      | 1000  | 1     |
    And a new game with the pieces O
    When the game ends with a score of 2500 at level 2
    Then the screen should be game-over
    And the player should be asked for initials
    When the player types QXZ
    And the player presses Backspace
    And the player types Y
    Then the initials should be "QXY"
    When the player presses Enter
    Then the screen should be high-scores
    And the high score list should be:
      | Initials | Score | Level |
      | AAA      | 5000  | 3     |
      | QXY      | 2500  | 2     |
      | BBB      | 1000  | 1     |
    And entry 2 should be highlighted
    And the scores file should contain:
      """
      AAA 5000 3
      QXY 2500 2
      BBB 1000 1
      """
    When the player presses Enter
    Then the screen should be main-menu
    And no entry should be highlighted

  Scenario: Initials are three letters A-Z
    Given a new game with the pieces O
    When the game ends with a score of 100 at level 0
    And the player types A1B
    And the player presses Space
    And the player types CD
    Then the initials should be "ABC"

  Scenario: Enter does nothing until three initials are entered
    Given a new game with the pieces O
    When the game ends with a score of 100 at level 0
    And the player types AB
    And the player presses Enter
    Then the screen should be game-over
    When the player types C
    And the player presses Enter
    Then the screen should be high-scores

  Scenario: An equal score doesn't push an entry out of a full list
    Given the high score list has 10 scores of 1000
    And a new game with the pieces O
    When the game ends with a score of 1000 at level 0
    Then the screen should be game-over
    And the player should not be asked for initials
    When the player presses Enter
    Then the screen should be main-menu
    And the high score list should have 10 entries

  Scenario: A new score goes below equal scores already in the list
    Given the high score list is:
      | Initials | Score | Level |
      | AAA      | 1000  | 3     |
      | BBB      | 500   | 1     |
    And a new game with the pieces O
    When the game ends with a score of 1000 at level 2
    And the player types NEW
    And the player presses Enter
    Then the high score list should be:
      | Initials | Score | Level |
      | AAA      | 1000  | 3     |
      | NEW      | 1000  | 2     |
      | BBB      | 500   | 1     |
    And entry 2 should be highlighted

  Scenario: Esc also leaves the game over screen
    Given the high score list has 10 scores of 1000
    And a new game with the pieces O
    When the game ends with a score of 50 at level 0
    And the player presses Esc
    Then the screen should be main-menu

  Scenario: A score above the lowest entry pushes it out of a full list
    Given the high score list has 10 scores of 1000
    And a new game with the pieces O
    When the game ends with a score of 1001 at level 4
    And the player types NEW
    And the player presses Enter
    Then the high score list should have 10 entries
    And entry 1 should be highlighted

  Scenario: The high scores page is reached from the main menu
    When the player presses Down
    And the player presses Enter
    Then the screen should be high-scores
    When the player presses Esc
    Then the screen should be main-menu
