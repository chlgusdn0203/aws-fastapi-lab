# ADR 002. 단일 EC2와 Session Manager로 AWS 기본 환경 검증

## 문제

하나의 AWS 리전에서 네트워크, 호스트, 관리 권한을 코드로 재현하고 정리할 수 있어야 한다. 이후 같은 애플리케이션으로 RDS 및 ALB를 비교할 기준 구성이 필요하다.

## 선택과 이유

| 결정 | 선택 이유 | 대안 및 한계 |
| --- | --- | --- |
| 서울 리전, VPC와 퍼블릭 서브넷 각 1개 | 국내 실습 기준 리전을 고정한다. 인터넷 게이트웨이 경로와 인스턴스 단위 퍼블릭 IPv4로 SSM HTTPS 연결을 구성한다. 서브넷의 자동 IP 할당은 끈다. | 프라이빗 EC2와 NAT Gateway 또는 SSM용 인터페이스 엔드포인트는 공개 주소 없이 운영할 수 있다. 정기 비용이 추가되고, 엔드포인트 구성은 이미지 다운로드 경로도 따로 고려해야 한다. |
| AL2023 x86_64, `t3.micro`, 12 GiB gp3 | 현재 CI에서 쓰는 x86_64 계열과 맞추고, OS와 소규모 컨테이너 실습에 필요한 메모리·디스크 여유를 둔다. T3 Standard 크레딧 모드로 초과 크레딧 과금을 피한다. | 더 작은 인스턴스의 메모리 여유와 ARM 이미지 호환성은 별도 검증이 필요하다. CPU 크레딧 소진 후 제한이 성능 수치에 영향을 줄 수 있다. |
| Session Manager, 인바운드 0개 | 관리자는 IAM으로 세션을 열고 SSM Agent는 HTTPS로 외부 AWS 엔드포인트에 연결한다. SSH 키와 22번 포트 운영 부담을 줄인다. | 아웃바운드 443은 목적지 전체에 허용한다. 외부 서비스 사용이 제한된 환경에서는 프라이빗 엔드포인트와 세분화한 이그레스 정책을 검토한다. |
| EC2 인스턴스 역할 + SSM 기본 관리 정책 | EC2 서비스만 역할을 수임한다. 인스턴스에는 AWS가 문서화한 `AmazonSSMManagedInstanceCore`를 부여하고, 운영자와 Terraform 실행자의 권한을 분리한다. | 이 관리형 정책에는 SSM 채널 외 Parameter Store 조회 등도 포함된다. 앱용 시크릿은 별도의 범위 제한 권한으로 설계해야 한다. |
| 암호화된 gp3 및 IMDSv2 필수 | 장치에 저장되는 데이터를 암호화한다. IMDSv2는 메타데이터 조회에 토큰을 요구한다. 홉 제한은 1로 설정한다. | EC2 내부 관리 절차와 컨테이너에 필요한 AWS 권한을 Phase 4에서 다시 확인한다. 루트 디스크는 인스턴스 종료 시 삭제하도록 설정했다. |
| 별도 S3 상태 버킷과 S3 잠금 | 상태 파일은 Terraform 리소스 주소와 AWS 리소스 ID를 매핑한다. S3 객체 버전 관리로 복구 경로를 두고, 잠금으로 동시 변경을 직렬화한다. | 로컬 상태는 개인 실습에는 간단하지만 공유·복구가 어렵다. 기존 DynamoDB 기반 잠금은 HashiCorp가 사용 중단을 안내한다. |

## 구성 전환

Phase 3의 `infra/`는 구성 A의 호스트 기준 코드다. `configuration` 변수와 `Config` 태그, 상태 키 경로를 연결한다. B·C는 현재 변수 검증에서 실패한다. Phase 7에서 공통 VPC·EC2·SSM 부분을 재사용하고, 인스턴스 수·프라이빗 DB 서브넷·ALB를 구성별 입력으로 켠다. **각 구성에 별도 상태 키를 사용**해 A 리소스를 B 또는 C로 잘못 치환하는 일을 방지한다. 공통 AMI를 고정할 때는 `ami_id`, 애플리케이션은 동일 이미지 태그를 사용한다.

| 구성 | AWS 배치 | 장애 지점 | 상태 키 예 |
| --- | --- | --- | --- |
| A 기준 코드 | 퍼블릭 서브넷 EC2 1대. 같은 호스트에 Compose DB를 올리는 작업은 Phase 4 | EC2·AZ·로컬 DB 디스크 | `aws-fastapi-lab/lab/a/terraform.tfstate` |
| B 계획 | EC2 1대와 비공개 Single-AZ RDS. DB 서브넷 그룹은 2개 AZ의 프라이빗 서브넷 사용 | EC2·Single-AZ RDS | `aws-fastapi-lab/lab/b/terraform.tfstate` |
| C 계획 | 2개 AZ의 인터넷 ALB와 EC2 2대, 비공개 Single-AZ RDS. 앱 인바운드는 ALB 보안 그룹으로 제한 | Single-AZ RDS | `aws-fastapi-lab/lab/c/terraform.tfstate` |

Phase 3에서는 앱의 웹 접속이나 TLS를 검증할 호스트 설정이 없다. 앱 배포는 Phase 4에서 수행한다. 외부 공개가 승인되면 HTTP/HTTPS 흐름만 열고, DB 및 관리 포트는 닫힌 상태를 유지한다. 비용 수치는 [FinOps 비교 초안](finops-comparison.md)에 기록한다.

[Session Manager 전제 조건](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-prerequisites.html) · [SSM 관리형 정책](https://docs.aws.amazon.com/aws-managed-policy/latest/reference/AmazonSSMManagedInstanceCore.html) · [RDS VPC 구성](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_VPC.WorkingWithRDSInstanceinaVPC.html) · [Terraform S3 백엔드](https://developer.hashicorp.com/terraform/language/backend/s3)
