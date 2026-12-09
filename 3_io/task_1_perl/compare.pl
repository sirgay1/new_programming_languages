use strict;
use warnings;

binmode STDIN, ':raw';

sub read_line {
    my ($file) = @_;
    my $line = <$file>;
    $line =~ s/\r?\n\z// if defined $line;
    return $line;
}

sub open_input {
    my ($path) = @_;
    open my $file, '<:raw', $path or die "Cannot open '$path': $!\n";
    return $file;
}

sub write_value {
    my ($report, $side, $line) = @_;
    print {$report} $side, defined $line ? "\tTEXT\t$line\n" : "\tMISSING\n"
        or die "Cannot write report: $!\n";
}

my ($first_path, $second_path, $report_path) = map {
    my $path = read_line(\*STDIN);
    defined $path && length $path or die "Expected three file paths on stdin\n";
    $path;
} 1 .. 3;

my $first = open_input($first_path);
my $second = open_input($second_path);

my @report_stat = stat $report_path;
if (@report_stat) {
    for my $input ($first, $second) {
        my @input_stat = stat $input;
        if ($report_stat[0] == $input_stat[0] && $report_stat[1] == $input_stat[1]) {
            die "Report '$report_path' must be separate from the input files\n";
        }
    }
}
open my $report, '>:raw', $report_path or die "Cannot open '$report_path': $!\n";

my ($number, $matches, $differences) = (0, 0, 0);
while (1) {
    my $left = read_line($first);
    my $right = read_line($second);
    last unless defined $left || defined $right;
    ++$number;
    if (defined $left && defined $right && $left eq $right) {
        ++$matches;
    } else {
        ++$differences;
        print {$report} "LINE $number\n" or die "Cannot write '$report_path': $!\n";
        write_value($report, 'FIRST', $left);
        write_value($report, 'SECOND', $right);
    }
}

close $report or die "Cannot close '$report_path': $!\n";
print "MATCHES $matches\nDIFFERENCES $differences\n";
