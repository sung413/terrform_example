# version 명시
terraform {
  required_version = "~>1.14.0"
  required_providers {
    aws = {
      source = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

# 1. provider 설정
provider "aws" {
    region = "ap-northeast-2" # 서울
}

# 2. vpc 및 네트워크 생성 (인프라의 기초 공사)
# vpc
resource "aws_vpc" "main" {
    cidr_block           = "10.0.0.0/16"
    enable_dns_hostnames = true
    # enable_dns_support = true
    tags                 = {
                            Name = "lecture-vpc"
                        }
}
# igw
resource "aws_internet_gateway" "igw" {
    # 위에서 만들어진 vpc 의 id 를 사용
    vpc_id = aws_vpc.main.id
    tags   = { # 태그는 오브젝트 형태로 작성
                Name = "lecture-igw"
            }
}

# 현재 리전에서 사용가능한 가용영역 데티어 가져오기
data "aws_availability_zones" "available" {
    state = "available"
}

# public subnet
resource "aws_subnet" "public_subnet" {
    vpc_id                  = aws_vpc.main.id
    cidr_block              = "10.0.1.0/24" # 256개의 ip를 할당
    availability_zone       = data.aws_availability_zones.available.names[0] # 현재 리전에서 사용가은한 가용영역 데티어 가져오기
    map_public_ip_on_launch = true # 해당 서브넷에 생기는 서버는 public ip를 할당받음
    tags                    = { # 태그는 오브젝트 형태로 작성   
                                    Name = "lecture-public-subnet"
                                }
}
# route table
resource "aws_route_table" "public_rt" {
    vpc_id = aws_vpc.main.id
    # 라우팅 규칙 (0.0.0.0/0: 모든 트래픽을 igw 로 라우팅)
    route {
        cidr_block = "0.0.0.0/0"
        gateway_id = aws_internet_gateway.igw.id
    }
    tags   = { # 태그는 오브젝트 형태로 작성   
                Name = "lecture-public-route-table"
            }
}
# public subnet을 위의 라우팅 테이블로 연결
resource "aws_route_table_association" "a" {
    subnet_id      = aws_subnet.public_subnet.id # 만든 퍼블릭 서브넷
    route_table_id = aws_route_table.public_rt.id # 만든 라우팅 테이블로 연결
}

# pem 파일 관련 작업
# 알고리즘 결정
resource "tls_private_key" "pk" {
    algorithm = "RSA"
    rsa_bits  = 4096
}
# 키등록
resource "aws_key_pair" "kp" {
    key_name = "lecture-key"
    public_key = tls_private_key.pk.public_key_openssh
}
# 개인키 가져오기
resource "local_file" "ssh_key" {
    # ${path.module} 현재 실행 경로
    filename = "${path.module}/lecture-key.pem"
    content  = tls_private_key.pk.private_key_pem
    file_permission = "0600"
}

# 보안그룹
resource "aws_security_group" "ssh_sg" {
    name = "allow-ssh"
    vpc_id = aws_vpc.main.id
    ingress {
        from_port = 22
        to_port = 22
        protocol = "tcp"
        cidr_blocks = ["0.0.0.0/0"]
    }
    egress {
        from_port = 0
        to_port = 0
        protocol = "-1" # 모든 프로토콜
        cidr_blocks = ["0.0.0.0/0"]
    }
}

data "aws_ami" "latest_al2023" {
    most_recent = true
    owners = ["amazon"]
    filter {
        name = "name"
        values = ["al2023-ami-*-x86_64"]
    }
}

resource "aws_instance" "my_ec2" {
    ami = data.aws_ami.latest_al2023.id
    instance_type = "t3.micro"
    subnet_id = aws_subnet.public_subnet.id
    vpc_security_group_ids = [aws_security_group.ssh_sg.id]
    key_name = aws_key_pair.kp.key_name
    tags = {
        Name = "my-ec2"
    }
}