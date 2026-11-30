
# VPC
resource "aws_vpc" "staging_vpc" {
  cidr_block           = "10.30.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "project2-staging-vpc"
  }
}

# Internet Gateway
resource "aws_internet_gateway" "staging_igw" {
  vpc_id = aws_vpc.staging_vpc.id

  tags = {
    Name = "project2-staging-igw"
  }
}

# Public Subnet
resource "aws_subnet" "staging_public_subnet" {
  vpc_id                  = aws_vpc.staging_vpc.id
  cidr_block              = "10.30.1.0/24"
  availability_zone       = "eu-north-1a"
  map_public_ip_on_launch = false

  tags = {
    Name = "project2-staging-public-subnet"
  }
}

# Public Route Table
resource "aws_route_table" "staging_public_rt" {
  vpc_id = aws_vpc.staging_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.staging_igw.id
  }

  tags = {
    Name = "project2-staging-public-rt"
  }
}

# Associate Route Table with Public Subnet
resource "aws_route_table_association" "staging_public_assoc" {
  subnet_id      = aws_subnet.staging_public_subnet.id
  route_table_id = aws_route_table.staging_public_rt.id
}
