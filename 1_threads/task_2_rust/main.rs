use std::io::{self, BufRead, Write};
use std::thread;

fn scan(
    heights: &[i32],
    rows: usize,
    columns: usize,
    vertical: bool,
    reversed: bool,
) -> Vec<bool> {
    let (lines, length) = if vertical { (columns, rows) } else { (rows, columns) };
    let mut visible = vec![false; heights.len()];
    for line in 0..lines {
        let mut maximum = i64::MIN;
        for step in 0..length {
            let offset = if reversed { length - 1 - step } else { step };
            let index = if vertical {
                offset * columns + line
            } else {
                line * columns + offset
            };
            let height = i64::from(heights[index]);
            if height > maximum {
                visible[index] = true;
                maximum = height;
            }
        }
    }
    visible
}

fn main() -> io::Result<()> {
    let mut input = io::stdin().lock();
    let mut row_text = String::new();
    input.read_line(&mut row_text)?;
    let mut dimensions = row_text.split_whitespace();
    let rows: usize = dimensions.next().expect("map height").parse().expect("integer height");
    let columns: usize = dimensions.next().expect("map width").parse().expect("integer width");
    assert!(dimensions.next().is_none(), "expected height and width");
    assert!((1..=2000).contains(&rows) && (1..=2000).contains(&columns));

    let mut heights = Vec::with_capacity(rows * columns);
    for row in 0..rows {
        row_text.clear();
        input.read_line(&mut row_text)?;
        heights.extend(
            row_text.split_whitespace().map(|token| token.parse::<i32>().expect("integer elevation")),
        );
        assert_eq!(heights.len(), (row + 1) * columns, "incorrect row width");
    }

    let masks = thread::scope(|scope| {
        let directions = [(true, false), (false, true), (true, true), (false, false)];
        directions
            .map(|(vertical, reversed)| {
                let heights = &heights;
                scope.spawn(move || scan(heights, rows, columns, vertical, reversed))
            })
            .map(|worker| worker.join().expect("visibility worker failed"))
    });

    let mut output = io::BufWriter::new(io::stdout().lock());
    let mut line = Vec::with_capacity(columns * 5);
    for row in 0..rows {
        line.clear();
        for column in 0..columns {
            if column != 0 {
                line.push(b' ');
            }
            let index = row * columns + column;
            for mask in &masks {
                line.push(b'0' + u8::from(mask[index]));
            }
        }
        line.push(b'\n');
        output.write_all(&line)?;
    }
    output.flush()
}
