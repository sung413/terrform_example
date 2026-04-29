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
    ingress {
        from_port = 80
        to_port = 80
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

# 생성된 ec2의 public ip를 출력
output "instance_public_ip" {
    value = aws_instance.my_ec2.public_ip
}

resource "local_file" "ansible_inventory" {
    filename = "${path.module}/inventory.yml"
    content = yamlencode({
        all = {
            hosts = {
                "${aws_instance.my_ec2.public_ip}" = {
                    ansible_user = "ec2-user"
                    ansible_ssh_private_key_file = "${path.module}/lecture-key.pem"
                }
            }
        }
    })
}


# ansible.cfg 파일 생성\
resource "local_file" "ansible_config" {
    filename = "${path.module}/ansible.cfg"
    content = <<-EOF
        [defaults]
        inventory = ${path.module}/inventory.yml
        host_key_checking = False
    EOF
}

# ec2가 만들어져야한다.
# inventory.yml 파일이 생성되어야한다.
# ansible.cfg 파일이 생성되어야한다.


# 1. 인프라 생성 후 ansible playbook 실행 가능한  시간만큼 대기한다.
resource "terraform_data" "await_for_instance" {
    # 서버, 인벤토리, 설정 파일이 모두 준비된 이후에 이 블럭이 실행되도록 순서 보장
    depends_on = [aws_instance.my_ec2, local_file.ansible_inventory, local_file.ansible_config]

    # ec2 인스턴스의 id가 변경이된다면 다시 실행하도록
    # 즉, ec2가 새롭게 만들어지면 실행하도록 트리거 등록
    triggers_replace = aws_instance.my_ec2.id

    provisioner "local-exec" {
        command = "sleep 30"
    }
}

# 2. ansible playbook 실행
resource "terraform_data" "ansible_run" {
    depends_on = [terraform_data.await_for_instance]

    provisioner "local-exec" {
        command = "ansible-playbook site.yml"
    }
}