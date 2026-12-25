# abend-analyzer

A COBOL batch program that reads a mainframe job log, finds abends and JCL errors, and prints the likely cause of each one and what to check first.

It runs on a normal PC with [GnuCOBOL](https://gnucobol.sourceforge.io/). All logs in this repository are made up.

## Example

```
#    1  JOB: PAYDEMO1  STEP: STEP020            CODE: S0C7   REASON: 00000007
  LIKELY CAUSE: Non-numeric data was used in a numeric field.
  CHECK FIRST:  Find the failing field in the dump; check input data and VALUEs.
```

A summary at the end counts the abends, the JCL errors and how often each code was seen.

## Run it

On Ubuntu, or Ubuntu on Windows (WSL):

```
sudo apt install gnucobol
sh run.sh tests/logs/mixed.txt
```

The report is shown on screen and saved to `report.txt`. To choose another file, add its name: `sh run.sh my-log.txt my-report.txt`.

## Return codes

| Code | Meaning |
|---|---|
| 0 | No problems found |
| 4 | Problems found, and every code is in the table |
| 8 | Problems found, and some codes are not in the table |
| 16 | A file or the code table could not be used |

## How it works

1. Loads the abend codes from `data/abndtab.txt` into a table.
2. Reads the log and looks for three messages: `IEF450I` (step abended), `IEF452I` and `IEF453I` (JCL errors).
3. Takes out the job, step, abend code and reason code.
4. Looks up the code and writes the report.

To add a code, add two lines to `data/abndtab.txt`: a `C` line for the cause and an `A` line for the action. The program does not need to be recompiled.

The advice is a starting point. The dump and the messages around the abend are the real evidence.

## Tests

```
sh tests/run-tests.sh
```

The tests cover a clean log, a log with mixed problems, unknown codes, an empty log, missing files and a damaged code table.

## z/OS

The program has been tested with GnuCOBOL 3.1.2 only, not on z/OS. `jcl/ABNDRUN.jcl` is a sample. To use ordinary data sets on z/OS:

- Change the three `ORGANIZATION IS LINE SEQUENTIAL` clauses to `ORGANIZATION IS SEQUENTIAL`.
- Make each data set's record length match its `FD`: 133 for the log, 80 for the table and 100 for the report.

## Limits

- It reads only the three messages listed above.
- It does not read dumps.
- It does not flag steps that end with a high condition code.

## Licence

MIT. See [LICENSE](LICENSE).
