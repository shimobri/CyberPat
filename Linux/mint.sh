#!/bin/bash


set -euo pipefall
touch script_log.txt

log_message() {
  echo "$1" >> "script_log.txt"
}
