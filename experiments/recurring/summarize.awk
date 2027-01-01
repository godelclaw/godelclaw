# Read the normalized trial records. -v ms=N restricts scoring to
# proposals that had arrived and been checked by N milliseconds.
BEGIN {
    FS=OFS="\t"
    if (ms!="" && ms !~ /^[0-9]+([.][0-9]+)?$/) fail("deadline")
}
function fail(reason) {
    print "invalid measurements at line " NR " (" reason ")" > "/dev/stderr"
    error=1
    exit 1
}
function median(k, n, j, h, v) {
    for(j=2;j<=n;j++) {
        v=t[k,j]
        for(h=j;h>1 && t[k,h-1]>v;h--) t[k,h]=t[k,h-1]
        t[k,h]=v
    }
    return (t[k,int((n+1)/2)]+t[k,int(n/2)+1])/2000000
}
NR==1 { if ($1!="model" || $7!="key" || NF!=12) fail("header"); next }
{
    size=($2~/^(repairs|numbers)$/ ? 2 : 1)
    blank=(size==2 ? "--" : "-")
    missing=blank blank blank blank blank
    if (NF!=12 || length($7)!=5*size || (size==2 ? $7~/[^0-9]/ : $7~/[^A-E]/) || !$1 ||
        $2!~/^(letters|plain|repairs|numbers)$/ || $3!~/^[1-9][0-9]*$/ || $4!~/^(on|off)$/ ||
        $6!~/^[0-9]+$/ || $10!~/^[0-9]+$/ || $11!~/^[0-9]+$/ || $12!~/^[0-9]+$/)
        fail("columns")
    k=$1 OFS $2 OFS $3 OFS $4 OFS $5
    if (done[k,$6]++) fail("duplicate pack")
    if ((size SUBSEP $6) in key && key[size,$6]!=$7) fail("key disagreement")
    key[size,$6]=$7
    if ($5!~/^(solo|five|split|serial|share|chain)$/) fail("layout")
    if ($5~/^(share|chain)$/ && size!=2) fail("feedback on wrong job")
    width=($5=="solo" ? 1 : 5)
    if (split($8,v,",")!=width || split($9,arrival,",")!=width) fail("width")
    for(j=1;j<=5;j++) votes[j]=0
    for(i=1;i<=width;i++) {
        if (length(v[i])!=5*size || (size==2 ? v[i]~/[^0-9-]/ : v[i]~/[^A-E-]/)) fail("choices")
        if (arrival[i]!~/^[0-9]+$/ || arrival[i]+0>$10+0) fail("clock")
        if (i>1 && $5~/^(serial|chain)$/ && arrival[i]<arrival[i-1]) fail("serial order")
        if (i>1 && $5=="share" && arrival[i]<arrival[1]) fail("feedback order")
        if (v[i]==missing) malformed[k]++
        else if ($5!="split" && index(v[i],"-")) fail("partial response")
        for(j=1;j<=5;j++) {
            a=substr(v[i],(j-1)*size+1,size)
            if (index(a,"-") && a!=blank) fail("partial edit")
            if ($5=="split" && i!=j && a!=blank) fail("assignment")
            if (a!=blank && (ms=="" || arrival[i]<=ms*1000000)) {
                if (a==substr($7,(j-1)*size+1,size)) votes[j]++
                if (!total[NR,j,a]++) {
                    first[NR,j,a]=i
                    different[k]++
                }
            }
        }
    }
    full=1
    for(j=1;j<=5;j++) {
        if (votes[j]>0) solved[k]++; else full=0
        if (votes[j]>=3) majority[k]++
        # Rank distinct answers by support, breaking ties by worker slot.
        # Count checks up to the first success, or all if none passes.
        target=substr($7,(j-1)*size+1,size)
        rank=(votes[j]>0)
        for(i=1;i<=width;i++) {
            a=substr(v[i],(j-1)*size+1,size)
            if (first[NR,j,a]!=i) continue
            if (total[NR,j,a]==5) {
                unanimous[k]++
                if (a!=target) wrong[k]++
            }
            if (total[NR,j,a]>votes[j] ||
                (total[NR,j,a]==votes[j] && i<first[NR,j,target])) rank++
        }
        checks[k]+=rank
        if (votes[j]>0 && rank<=1) top[k]++
        if (votes[j]>0 && rank<=2) pair[k]++
    }
    if (!packs[k]) order[++groups]=k
    packs[k]++
    complete[k]+=full
    t[k,packs[k]]=$10+0
    tokens[k]+=$11+$12
    calls[k]+=width
}
END {
    if (error) exit 1
    if (!groups) fail("no batches")
    print "model","format","cap","reminder","layout","jobs","correct","byVote","perfectPacks","calls","invalid","tokens","variety","medianMs","top1","top2","checks","unanimous","unanimousWrong"
    for (i=1;i<=groups;i++) {
        k=order[i]
        n=packs[k]
        print k,5*n,solved[k]+0,(k~/\t(five|serial|share|chain)$/ ? majority[k]+0 : "-"),complete[k],calls[k],
              malformed[k]+0,tokens[k],sprintf("%.2f",different[k]/(5*n)),sprintf("%.1f",median(k,n)),
              top[k]+0,pair[k]+0,checks[k]+0,unanimous[k]+0,wrong[k]+0
    }
}
