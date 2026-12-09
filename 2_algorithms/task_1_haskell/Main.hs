import Data.Array (Array, (!), array, listArray)

solveChain :: Int -> [Integer] -> (Integer, String)
solveChain count sizes = (fst (memo ! (1, count)), parenthesize 1 count)
  where
    dimensions = listArray (0, count) sizes

    -- The lazy array evaluates each subchain once, when it is first needed.
    memo :: Array (Int, Int) (Integer, Int)
    memo = array ((1, 1), (count, count))
      [ ((left, right), solve left right)
      | left <- [1 .. count], right <- [left .. count]
      ]

    solve left right
      | left == right = (0, left)
      | otherwise = minimum
          [ (fst (memo ! (left, split)) + fst (memo ! (split + 1, right))
                + dimensions ! (left - 1) * dimensions ! split * dimensions ! right,
             split)
          | split <- [left .. right - 1]
          ]

    parenthesize left right
      | left == right = "A" ++ show left
      | otherwise =
          let split = snd (memo ! (left, right))
          in "(" ++ parenthesize left split ++ " × "
                 ++ parenthesize (split + 1) right ++ ")"

main :: IO ()
main = do
  tokens <- words <$> getContents
  case tokens of
    first : rest
      | let count = read first, count >= 1, count <= 100
      , let sizes = map read rest, length sizes == count + 1, all (> 0) sizes -> do
          let (cost, order) = solveChain count sizes
          print cost
          putStrLn order
    _ -> ioError (userError "Expected n (1..100) and n + 1 positive dimensions")
