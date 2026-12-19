# FinOps 비교

## Phase 3 가격 기준

2026-12-19에 AWS 공식 서울 리전(`ap-northeast-2`) 온디맨드 USD 가격을 확인했다. 아래는 예산 산정을 위한 모델이다. 무료 혜택·크레딧·세금, 데이터 전송, 상태 버킷, 별도 로그·백업 비용은 별도로 확인한다. AWS 적용 및 AWS 실제 청구는 아직 수행하지 않았다.

| 항목 | 서울 기준 단가 | 가격 항목 |
| --- | ---: | --- |
| EC2 Linux 공유 테넌시 `t3.micro` | $0.013/시간 | `NYVHMS44MY8N2F3M` |
| EBS gp3 기본 성능 | $0.0912/GB·월 | `MTK7D9SGKGYR3JD6` |
| 퍼블릭 IPv4 | $0.005/주소·시간 | VPC 공식 요금 |
| RDS for MariaDB `db.t4g.micro` Single-AZ | $0.025/시간 | `QT9S5MUGTQZ7NNWZ` |
| RDS gp3 Single-AZ | $0.131/GB·월 | `3TZJNNJAT7WAYW56` |
| ALB 기본 | $0.0225/시간 | `VUV9M7PZ543S2SC9` |
| ALB 사용량 | $0.008/LCU·시간 | `CX4ZBV2SE6F5HJV3` |
| NAT Gateway, 미적용 | $0.059/시간 + $0.059/처리 GB | `P63FHTYZXQBC6HX5`, `HC3MBQKUG7PB4BYX`. 주소 및 데이터 전송 별도 |
| RDS Multi-AZ, 미적용 | $0.051/시간 + $0.262/GB·월 | `GR2V5W28QKH9R47R`, `W6YZY3R7VJ9EUXZ7` |

출처는 AWS Price List의 리전별 온디맨드 카탈로그다. [EC2·EBS·NAT 카탈로그](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonEC2/current/ap-northeast-2/index.json) · [RDS 카탈로그](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonRDS/current/ap-northeast-2/index.json) · [ALB 카탈로그](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AWSELB/current/ap-northeast-2/index.json) · [퍼블릭 IPv4 요금](https://aws.amazon.com/vpc/pricing/)

| 구성 | 예상 시간당 고정비 | 예상 월 환산 고정비 | 산정 가정 |
| --- | ---: | ---: | --- |
| A. 단일 EC2 + 컨테이너 DB | $0.0195 | $14.23 | EC2 1대, gp3 12 GiB, 퍼블릭 IPv4 1개 |
| B. 단일 EC2 + RDS | $0.0481 | $35.10 | A의 EC2 비용 + Single-AZ RDS 1대와 gp3 20 GiB |
| C. ALB + EC2 2대 + RDS | $0.1001 + LCU | $73.06 + LCU | A의 EC2 비용 × 2 + B와 같은 DB + ALB + ALB 퍼블릭 IPv4 2개 가정 |

월 환산은 시간 단가 × 730에 월 스토리지 비용을 더했다. 시간당 고정비는 월 환산을 730으로 나눈 비교용 수치다. A의 **2시간 실습 고정비는 약 $0.039**다. C의 ALB 퍼블릭 IPv4 개수는 가정이므로 Phase 7에 실제 사용량으로 바꾼다. 예를 들어 평균 1 LCU가 730시간 지속되면 ALB의 LCU 비용이 $5.84 더해진다. 20 GiB 기준 RDS를 Multi-AZ로 바꾸면 B 또는 C의 월 환산 고정비에서 약 $21.60 증가한다. NAT Gateway 1개의 월 환산 게이트웨이 시간 비용은 $43.07이며 IPv4와 처리량은 별도다. [ALB 요금 계산 방식](https://aws.amazon.com/elasticloadbalancing/pricing/) · [RDS gp3 크기](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_Storage.html)

## Phase 7 실측 기록

| 구성 | 시간당 비용 | 월 환산 비용 | p50/p95 | 최대 안정 RPS | 오류율 | 장애 복구 시간 | SPOF | 운영 복잡도 | 결론 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| A | 미측정 | 미측정 | 미측정 | 미측정 | 미측정 | 미측정 | 단일 EC2·AZ·로컬 DB | 평가 대기 | 실측 후 기록 |
| B | 미측정 | 미측정 | 미측정 | 미측정 | 미측정 | 미측정 | 단일 EC2·Single-AZ RDS | 평가 대기 | 실측 후 기록 |
| C | 미측정 | 미측정 | 미측정 | 미측정 | 미측정 | 미측정 | Single-AZ RDS | 평가 대기 | 실측 후 기록 |

측정 전 AWS Budgets 알림과 최대 가동 시간, 데이터 수집 위치, 같은 리전·AMI·앱 이미지·부하 조건을 기록한다. 각 구성의 반복 시험을 최소 3회 수행해 원본 결과와 중앙값을 보관한다. 비용 대조에서는 EC2·EBS·IPv4·RDS 스토리지와 백업·ALB와 LCU·데이터 전송·로그·상태 저장을 확인한다. 비용 배분용 `Project`, `Env`, `Owner`, `Config` 키는 활성화와 다음 청구 데이터 갱신이 필요하다. 대조 시점과 미반영 항목을 기록한다. [비용 배분 태그 활성화](https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/activating-tags.html)
