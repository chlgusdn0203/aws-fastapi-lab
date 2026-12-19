# ADR 001. 로컬 DB와 RDS 비교 실습에 MariaDB 사용

- **문제**　앱 저장·조회, 의존성 장애, 백업·복원을 실습하고 같은 앱으로 컨테이너 DB와 RDS를 비교해야 한다.
- **선택**　로컬 MariaDB 11.4와 PyMySQL을 사용한다. RDS에서는 같은 MariaDB 계열을 사용할 계획이다. 적용 전 해당 리전에서 지원하는 엔진 버전을 공식 문서로 확인한다.
- **대안**　PostgreSQL도 RDS로 이전할 수 있고 `pg_dump`와 `pg_restore`를 사용할 수 있다. MariaDB에서는 `mariadb-dump`와 `mariadb` 클라이언트로 논리 백업·복원을 실습한다.
- **이유**　MariaDB 운영 경험을 활용해 Phase 1에서 새 DB 엔진과 도구를 배우는 시간을 줄인다. DB 주소·계정·인증서를 환경 설정으로 주입해 구성별 앱 코드와 이미지를 공유한다.
- **비용**　로컬 컨테이너는 호스트 CPU·메모리·디스크를 사용한다. RDS는 엔진, 리전, 인스턴스, 스토리지, 백업 조건을 정한 뒤 같은 기준으로 견적을 비교한다. 현재 가격·청구는 미측정이다.
- **한계**　단일 볼륨에는 고가용성이 없다. 초기화 SQL은 첫 볼륨 생성 때 적용된다. 외부 DB는 스키마와 권한을 별도로 준비한다. 앱은 요청마다 연결하므로 부하 측정에 연결 오버헤드가 포함된다.

[Amazon RDS for MariaDB](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_MariaDB.html) · [MariaDB 덤프로 RDS에 가져오기](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/mariadb-importing-data-external-database.html) · [Amazon RDS for PostgreSQL](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/CHAP_PostgreSQL.html)
