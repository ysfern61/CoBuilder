mlx_lm.lora \
  --model mlx-community/Phi-4-mini-instruct-4bit \
  --train \
  --data ./data \
  --iters 600 \
  --batch-size 4 \
  --steps-per-report 25 \
  --steps-per-eval 50 \
  --save-every 100 \
  --adapter-path ./adapters/belge-uretim

 


  1 epoch ≈ (toplam train örnek sayısı) / batch_size
        = 960 / 4
        = 240 iterasyon

        1000 / 240 ≈ 4.2 epoch