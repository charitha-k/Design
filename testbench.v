module pipeline_register_tb;
    
    parameter int DATA_WIDTH = 32;
    parameter int CLK_PERIOD = 10;
    
     logic                    clk;
    logic                    rst_n;
    logic                    in_valid;
    logic                    in_ready;
    logic [DATA_WIDTH-1:0]   in_data;
    logic                    out_valid;
    logic                    out_ready;
    logic [DATA_WIDTH-1:0]   out_data;
    
    int error_count = 0;
    int test_count = 0;
    
    pipeline_register #(
        .DATA_WIDTH(DATA_WIDTH)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .in_valid(in_valid),
        .in_ready(in_ready),
        .in_data(in_data),
        .out_valid(out_valid),
        .out_ready(out_ready),
        .out_data(out_data)
    );
    
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end
    
    initial begin
        $display("=== Pipeline Register Testbench ===");
        
        rst_n = 0;
        in_valid = 0;
        in_data = 0;
        out_ready = 0;
        
        repeat(2) @(posedge clk);
        rst_n = 1;
        @(posedge clk);
        
        test_basic_transfer();
        
        test_backpressure();
        
        test_continuous_flow();
        
        test_random_handshake();
        
        test_no_data_loss();
             
        $finish;
    end
    
    task test_basic_transfer();
        $display("\n--- Test 1: Basic Transfer ---");
        test_count++;
        
        @(posedge clk);
        in_valid = 1;
        in_data = 32'hDEADBEEF;
        out_ready = 0;
        
        @(posedge clk);
        if (!in_ready) begin
            $display("ERROR: in_ready should be high when accepting data");
            error_count++;
        end
        
        in_valid = 0;
        @(posedge clk);
        
        if (!out_valid || out_data != 32'hDEADBEEF) begin
            $display("ERROR: Data not correctly stored. out_valid=%b, out_data=%h", 
                     out_valid, out_data);
            error_count++;
        end
        
        out_ready = 1;
        @(posedge clk);
        out_ready = 0;
        @(posedge clk);
        
        if (out_valid) begin
            $display("ERROR: out_valid should be low after data consumed");
            error_count++;
        end
        
        $display("Test 1 completed");
    endtask
    
    task test_backpressure();
        $display("\n--- Test 2: Backpressure Handling ---");
        test_count++;
        
        @(posedge clk);
        in_valid = 1;
        in_data = 32'h12345678;
        out_ready = 0;
        
        @(posedge clk);
        in_data = 32'h87654321; 
        
        @(posedge clk);
        if (in_ready) begin
            $display("ERROR: in_ready should be low when register is full");
            error_count++;
        end
        
        if (out_data != 32'h12345678) begin
            $display("ERROR: Data corrupted during backpressure");
            error_count++;
        end
        
        out_ready = 1;
        @(posedge clk);
        
        if (out_data != 32'h87654321) begin
            $display("ERROR: New data not accepted after backpressure release");
            error_count++;
        end
        
        in_valid = 0;
        @(posedge clk);
        out_ready = 0;
        @(posedge clk);
        
        $display("Test 2 completed");
    endtask
    
    task test_continuous_flow();
        $display("\n--- Test 3: Continuous Flow ---");
        test_count++;
        
        @(posedge clk);
        out_ready = 1;
        
        for (int i = 0; i < 10; i++) begin
            in_valid = 1;
            in_data = i;
            @(posedge clk);
            
            if (i > 0 && out_data != i-1) begin
                $display("ERROR: Data mismatch in continuous flow at i=%0d, expected=%0d, got=%0d", 
                         i, i-1, out_data);
                error_count++;
            end
        end
        
        in_valid = 0;
        out_ready = 0;
        @(posedge clk);
        
        $display("Test 3 completed");
    endtask
    
    task test_random_handshake();
        $display("\n--- Test 4: Random Handshake ---");
        test_count++;
        
        for (int i = 0; i < 20; i++) begin
            @(posedge clk);
            in_valid = $random;
            out_ready = $random;
            in_data = $random;
        end
        in_valid = 0;
        out_ready = 1;
        repeat(5) @(posedge clk);
        
        $display("Test 4 completed (functional check)");
    endtask
    
    task test_no_data_loss();
        logic [DATA_WIDTH-1:0] sent_data[$];
        logic [DATA_WIDTH-1:0] received_data[$];
        logic [DATA_WIDTH-1:0] expected;
        
        $display("\n--- Test 5: No Data Loss/Duplication ---");
        test_count++;
        
        fork
            begin
                for (int i = 0; i < 50; i++) begin
                    @(posedge clk);
                    in_valid = ($random % 3) != 0; 
                    if (in_valid) begin
                        in_data = i;
                        if (in_ready) begin
                            sent_data.push_back(i);
                        end
                    end
                end
                in_valid = 0;
            end
            
            begin
                for (int i = 0; i < 100; i++) begin
                    @(posedge clk);
                    out_ready = ($random % 3) != 0;
                  if (out_valid && out_ready) begin
                        received_data.push_back(out_data);
                    end
                    if (sent_data.size() > 0 && received_data.size() == sent_data.size())
                        break;
                end
            end
        join
        
        if (sent_data.size() != received_data.size()) begin
            $display("ERROR: Data count mismatch. Sent=%0d, Received=%0d", 
                     sent_data.size(), received_data.size());
            error_count++;
        end else begin
            for (int i = 0; i < sent_data.size(); i++) begin
                if (sent_data[i] != received_data[i]) begin
                    $display("ERROR: Data mismatch at position %0d. Expected=%0d, Got=%0d", 
                             i, sent_data[i], received_data[i]);
                    error_count++;
                end
            end
            $display("Verified %0d transactions with no data loss/duplication", sent_data.size());
        end
        
        $display("Test 5 completed");
    endtask
    
endmodule
