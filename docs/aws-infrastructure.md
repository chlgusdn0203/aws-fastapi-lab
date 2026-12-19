# Phase 3 AWS 기본 인프라 실행 절차

## 1. 목표와 구성

Terraform으로 AWS의 VPC, 서브넷, 인터넷 라우팅, 보안 그룹, EC2, IAM 인스턴스 역할을 관리한다. [ADR 002](adr-002-aws-baseline.md)에 결정 근거와 대안을 기록했다. 그림은 Terraform 코드에 정의된 관리 접속 경로다. AWS 연결은 승인 후 검증한다.

```mermaid
flowchart LR
    Operator["관리자"] -->|"IAM 인증 및 세션 요청"| SSM["AWS Systems Manager"]
    subgraph VPC["VPC 10.42.0.0/16"]
        IGW["인터넷 게이트웨이"]
        subgraph Public["퍼블릭 서브넷 10.42.1.0/24"]
            subgraph SG["보안 그룹 · 인바운드 0 · 아웃바운드 TCP 443"]
                EC2["EC2 · AL2023 · SSM Agent"]
                Disk["암호화된 EBS gp3"]
                EC2 --- Disk
            end
        end
    end
    EC2 -->|"기본 라우트 · 퍼블릭 IPv4"| IGW
    IGW -->|"SSM Agent HTTPS 세션"| SSM
    Role["EC2 인스턴스 역할"] -.-> EC2
    TF["Terraform 실행자"] -->|"상태 객체 + 잠금 파일"| S3["별도 비공개 S3 버킷 · 사전 준비"]
```

## 2. 로컬 검증

저장소 루트의 PowerShell에서 실행한다. `init -backend=false`는 AWS 상태 백엔드 연결을 건너뛰고 provider를 설치한다. `test`는 이 저장소의 모의 provider로 계획을 검증한다. 테스트용 계정 번호와 AMI는 가짜 입력이다.

```powershell
terraform -chdir=infra init -backend=false -input=false
terraform -chdir=infra fmt -check -recursive
terraform -chdir=infra validate
terraform -chdir=infra test
```

성공 기준은 fmt·validate 종료 코드 0과 테스트 3개 통과다. `.terraform.lock.hcl`은 팀과 CI가 같은 provider 버전 및 검증 해시를 쓰도록 커밋한다. [Terraform provider 모의 테스트](https://developer.hashicorp.com/terraform/language/tests/mocking)

## 3. 클라우드 검증 전 준비

아래는 **실사용 AWS 계정 접근과 적용 승인을 받은 뒤** 진행한다. 먼저 서울 리전에서 실습할 AWS 계정과 단기 자격 증명 프로필을 확인한다. 기존 결제 알림을 확인하거나 승인받은 뒤 AWS Budgets 알림과 수신자를 준비한다. 알림은 비용 발생을 즉시 멈추는 장치가 아니므로 **최대 가동 2시간**을 기준으로 종료 시간을 따로 정한다. [AWS Budgets 동작](https://docs.aws.amazon.com/cost-management/latest/userguide/budgets-managing-costs.html)

- 상태 버킷은 워크로드 밖에서 관리한다. 같은 리전의 승인된 기존 버킷을 사용하거나 별도 승인을 받아 준비한다. 퍼블릭 액세스 차단, 버전 관리, 기본 암호화, HTTPS 전용 정책을 확인한다. 워크로드 제거 이후에도 해당 버킷과 상태 버전을 별도 보관 정책으로 관리한다.
- 실행 권한은 해당 버킷에서 상태 키에 대한 목록·읽기·쓰기를, 같은 키의 `.tflock`에는 읽기·쓰기·삭제를 허용한다. 상태 객체 삭제 권한은 정상 잠금 해제에 필요하지 않다. 사용자 관리 KMS 키를 사용하는 환경이면 승인된 키 권한도 별도로 확인한다.
- Terraform provider와 S3 backend의 허용 계정 ID를 저장소의 예시에서 각각 지정한다. Terraform 실행자와 SSM 접속 운영자는 분리해서 검토한다. `iam:PassRole`은 이 실습의 EC2 역할과 EC2 서비스로 제한할 수 있는지 확인한다.
- `backend.hcl`, `terraform.tfvars`, 상태와 저장된 계획 파일을 버전 관리에서 제외한다. 비밀번호·토큰은 Terraform 입력, EC2 user data, 상태에 전달하지 않는다. `sensitive` 표시는 화면의 출력 제어이므로 상태 및 계획 파일의 읽기 권한을 별도로 제한한다.

[Terraform S3 백엔드와 필요한 IAM 동작](https://developer.hashicorp.com/terraform/language/backend/s3) · [세션 연결 권한](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-getting-started-restrict-access.html)

### 계획과 적용

PowerShell 예시다. `infra/backend.hcl.example`, `infra/terraform.tfvars.example`을 각각 `backend.hcl`, `terraform.tfvars`로 복사한 뒤 **예시 값을 승인된 값으로 먼저 바꾼다**. AWS 계정 ID와 자격 증명은 로컬 설정에서 확인한다.

```powershell
aws sts get-caller-identity --query Account --output text
terraform -chdir=infra init -reconfigure -backend-config=backend.hcl
terraform -chdir=infra plan -out=baseline.tfplan
terraform -chdir=infra show baseline.tfplan
```

계획에서 계정·리전·구성 `A`, EC2 1대, 암호화된 12 GiB gp3, 퍼블릭 IPv4 1개, 인바운드 규칙 0개, SSM 역할, 태그를 확인한다. 적용 범위와 [예상 비용](finops-comparison.md)을 보고 승인받은 후 그 계획 파일을 적용한다.

```powershell
terraform -chdir=infra apply baseline.tfplan
$instanceId = terraform -chdir=infra output -raw instance_id
aws ssm describe-instance-information --region ap-northeast-2 --filters "Key=InstanceIds,Values=$instanceId"
aws ssm start-session --region ap-northeast-2 --target $instanceId
```

`PingStatus=Online`과 세션에서 `cat /etc/os-release`가 성공하는지 확인한다. AWS CLI 접속에는 Session Manager 플러그인이 필요하며 Systems Manager 콘솔에서도 세션을 열 수 있다. DB나 웹 접속은 Phase 4의 배포 및 readiness 검증에 포함한다. [Session Manager 세션 시작](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-sessions-start.html)

### 제거와 잔여 리소스 확인

제거 전에 보관 대상 데이터가 있는지 확인한다. 이번 기반 호스트에는 애플리케이션 데이터가 없다. 같은 계정·리전·상태 키에서 제거 계획을 열어 이 실습 대상만 들어 있는지 확인하고, 승인된 가동 시간 내에 적용한다.

```powershell
terraform -chdir=infra plan -destroy -out=destroy.tfplan
terraform -chdir=infra show destroy.tfplan
# 승인된 제거 계획일 때 실행
terraform -chdir=infra apply destroy.tfplan
terraform -chdir=infra state list
```

- [ ] Terraform 상태 목록이 비었고 EC2가 종료됐다. EC2 루트 EBS·기본 ENI·퍼블릭 IPv4 할당이 사라졌다.
- [ ] 실습 VPC·서브넷·라우팅 테이블·인터넷 게이트웨이·보안 그룹·EC2 역할 및 인스턴스 프로파일이 제거됐다.
- [ ] 프로젝트 태그와 콘솔 목록으로 EBS 스냅샷, Elastic IP, 추가 ENI, NAT Gateway, ALB 및 타깃 그룹, RDS 및 스냅샷, CloudWatch 로그 그룹, ECR 저장소의 잔여 여부를 확인했다. 해당 단계에서 사용하지 않은 항목은 결과에 함께 표시한다.
- [ ] S3 상태 버킷과 예산 설정은 별도 관리 대상으로 남았는지 기록했다. 상태 버킷의 과거 버전과 로그 보관 비용은 별도로 확인한다.
- [ ] 가동·종료 시각과 비용 대조 날짜를 기록했다. Cost Explorer에 반영되면 예상 비용과 실제 청구를 대조한다.
