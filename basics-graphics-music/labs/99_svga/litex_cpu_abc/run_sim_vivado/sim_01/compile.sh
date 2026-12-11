for init_file in ../../litex/build/litex_soc_m2/gateware/*.init; do
    if [ -f "$init_file" ]; then
        cp "$init_file" .
    fi
done
xvlog -sv --incr --relax  -f systemverilog.f  -d COVERAGE -i ../../../../common
xvlog     --incr --relax  -f verilog.f  
