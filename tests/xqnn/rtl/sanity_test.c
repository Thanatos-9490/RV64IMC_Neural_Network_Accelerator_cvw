/* sanity_test.c - the modified core still runs ordinary mul/div code. 0 = pass. */
volatile long a = 123456789, b = 97;
int main(void)
{
    long p = a * b, q = a / b, r = a % b;
    return (p == 11975308533L && q == 1272750 && r == 39) ? 0 : 3;
}
