def show_board(board):
    print()
    for row in range(3):
        cells = []
        for col in range(3):
            value = board[row * 3 + col] or str(row * 3 + col + 1)
            cells.append(f" {value} ")
        print("|".join(cells))
        if row < 2:
            print("---+---+---")
    print()


def get_winner(board):
    lines = [
        (0, 1, 2), (3, 4, 5), (6, 7, 8),
        (0, 3, 6), (1, 4, 7), (2, 5, 8),
        (0, 4, 8), (2, 4, 6),
    ]

    for a, b, c in lines:
        if board[a] and board[a] == board[b] == board[c]:
            return board[a]
    return None


def play_game():
    board = [""] * 9
    player = "X"

    print("Tic-Tac-Toe (X and O)")
    print("Choose a square by entering a number from 1 to 9.")
    show_board(board)

    while True:
        choice = input(f"Player {player}, choose a square: ").strip()

        if len(choice) != 1 or choice not in "123456789":
            print("Please enter one number from 1 to 9.")
            continue

        index = int(choice) - 1
        if board[index]:
            print("That square is already taken. Choose an empty one.")
            continue

        board[index] = player
        show_board(board)

        winner = get_winner(board)
        if winner:
            print(f"Player {winner} wins!")
            return

        if all(board):
            print("It's a draw!")
            return

        player = "O" if player == "X" else "X"


if __name__ == "__main__":
    while True:
        play_game()
        again = input("Play another round? (y/n): ").strip().lower()
        if again not in ("y", "yes"):
            print("Thanks for playing!")
            break
