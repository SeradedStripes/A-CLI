BIN := "a_cli"
SRC := "a-cli"

default:
    @just --list

build:
    v -o {{BIN}} {{SRC}}/

run +args="": build
    ./{{BIN}} {{args}}

top: build
    ./{{BIN}} top

top-once: build
    ./{{BIN}} top --once

fmt:
    v fmt -w {{SRC}}/

vet:
    v vet {{SRC}}/

test:
    v test {{SRC}}/

check: vet test

clean:
    rm -f {{BIN}} a
