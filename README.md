# gh-lab

One command to start a RAIK183H lab.

```
gh extension install raik183h-labs/gh-lab
```

Then:

```
gh lab clone lab-loops-1
```

It asks who you are working with, sets up your team's repository, downloads the
code into `~/RAIK183H/Labs/`, and opens it in VS Code. It prints the `git clone`
command it runs, so you can see what is happening. Safe to run again any time:
if you close your terminal or come back the next day, run the same command.
(`gh lab accept lab-loops-1` still works too.)

## Working with a partner, or two

Type your teammates' GitHub usernames separated by spaces:

```
Their GitHub usernames, separated by spaces (press Enter if working alone): logan drew
```

Everyone on the team runs the same command and lists the *other* members. One
repository is created for the team — whoever ran it first — and everyone else is
added to it. Press Enter with nothing typed if you are working alone.

## Where your work goes

Labs go in `~/RAIK183H/Labs/` and homework goes in `~/RAIK183H/Homework/`. The
folders are created for you. If you would rather keep them somewhere else, `cd`
into that folder and run `gh lab --here` once.

## Editor

VS Code is the course editor. Each lab comes with its own workspace settings
(autosave, Checkstyle, Local History, and no AI inline suggestions) in the
lab's `.vscode/settings.json`, which `gh lab clone` repairs if it drifts. They
only apply inside the lab folder, never to the rest of your VS Code.

## If something goes wrong

```
gh lab --check
```

Prints your setup and marks anything broken in red. Show that output to your
instructor or a TA.

Full setup and troubleshooting instructions are in the course guide.
