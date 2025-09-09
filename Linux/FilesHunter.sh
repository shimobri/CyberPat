#!/bin/bash

# Purpose: Scan all user directories for non-work/game/media/archive file types on Mint/Ubuntu devices
# Outputs a list of matches to /home/Desktop/NonworkFiles.txt

OUTFILE="/home/Desktop/NonworkFiles.txt"
sudo touch "$OUTFILE"
sudo chmod 644 "$OUTFILE"

echo "Non-work file scan started at $(date)" | sudo tee "$OUTFILE" > /dev/null

# List of extensions to scan for
EXTENSIONS=(
    # Game files and configs
    sav pak wad dat rom iso rpf bsa vpk map mod esp esm ini cfg
    # Media/entertainment
    mp4 mkv avi mov mp3 flac wav aac srt sub ass nfo torrent cue ogg
    # Images
    jpg jpeg png gif webp bmp
    # Non-work docs/archives
    epub mobi rar
)

# Build the find expression
FIND_EXPR=""
for ext in "${EXTENSIONS[@]}"; do
    FIND_EXPR="$FIND_EXPR -iname '*.$ext' -o"
done
# Remove trailing '-o'
FIND_EXPR="${FIND_EXPR::-3}"

echo "Scanning for the following file types:" | sudo tee -a "$OUTFILE" > /dev/null
printf ".%s " "${EXTENSIONS[@]}" | sudo tee -a "$OUTFILE" > /dev/null
echo -e "\n" | sudo tee -a "$OUTFILE" > /dev/null

# Loop through all home directories
for dir in /home/* /root; do
    if [ -d "$dir" ]; then
        echo "Scanning $dir..." | sudo tee -a "$OUTFILE" > /dev/null
        # shellcheck disable=SC2086
        sudo find "$dir" \( $FIND_EXPR \) -type f -print | sudo tee -a "$OUTFILE" > /dev/null
        echo "" | sudo tee -a "$OUTFILE" > /dev/null
    fi
done

echo "Scan complete. Results saved to $OUTFILE"
