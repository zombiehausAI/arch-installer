# Kill an install part-way (after the plan is confirmed, during the package download), then let
# the main run start from whatever state that left behind.
sed "s|@D0@|$D0|g" "$SC/answers.conf" > /root/first.conf
echo ">>> first run: interrupted after 200 seconds"
timeout 200 bash "$P/arch-install.sh" --config /root/first.conf --unattended
echo ">>> first run ended with status $? (124 = interrupted)"
sync
echo ">>> second run"
