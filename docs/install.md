# Adding the queue on a computer

Each computer uses the normal GoDEX G500 driver, but sends to the server instead of a USB cable. Replace `print-server` with the server's name or address.

These steps have not been tried on a real Windows or macOS computer yet.

## Windows 10 and 11

1. Install the GoDEX G500 driver from GoDEX.
2. Open PowerShell as administrator and find the driver's exact name:

   ```powershell
   Get-PrinterDriver | Where-Object Name -like "*G500*"
   ```

3. Add the port and the printer:

   ```powershell
   Add-PrinterPort -Name "SPQ" -PrinterHostAddress "print-server" -PortNumber 9100
   Add-Printer -Name "Label queue" -DriverName "Godex G500" -PortName "SPQ"
   ```

4. In the printer's properties, set the label size, then print a test page.

## macOS

1. Install the GoDEX driver for macOS.
2. Find its model file and add the printer:

   ```sh
   lpinfo -m | grep -i g500
   sudo lpadmin -p LabelQueue -E -v socket://print-server:9100 -m MODEL_FROM_ABOVE
   ```

## Check from any Linux or macOS terminal

```sh
nc print-server 9100 < label.pdf
```

The job appears in `spq jobs` on the server.
